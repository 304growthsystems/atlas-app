begin;
create extension if not exists pgtap;

select no_plan();

-- Catalog, integrity, ownership, grants, immutability, and unchanged Storage.
select has_table(
  'public',
  'artwork_review_decisions',
  'immutable artwork review decision table exists'
);
select columns_are(
  'public',
  'artwork_review_decisions',
  array[
    'id',
    'organization_id',
    'placement_id',
    'artwork_package_id',
    'artwork_version_id',
    'reviewing_membership_id',
    'decision',
    'notes',
    'created_at'
  ],
  'review decision columns are exact'
);
select col_type_is(
  'public', 'artwork_review_decisions', 'id', 'uuid',
  'review decision ID is uuid'
);
select col_type_is(
  'public', 'artwork_review_decisions', 'decision', 'text',
  'review decision value is text'
);
select col_type_is(
  'public', 'artwork_review_decisions', 'notes', 'text',
  'review notes are text'
);
select col_type_is(
  'public', 'artwork_review_decisions', 'created_at',
  'timestamp with time zone',
  'review timestamp is timestamptz'
);
select col_not_null(
  'public', 'artwork_review_decisions', 'decision',
  'review decision is required'
);
select col_not_null(
  'public', 'artwork_review_decisions', 'created_at',
  'review timestamp is required'
);
select is(
  (
    select count(*)::bigint
    from pg_catalog.pg_constraint as constraint_row
    where constraint_row.conrelid =
        'public.artwork_review_decisions'::regclass
      and constraint_row.contype = 'f'
  ),
  4::bigint,
  'review decisions have organization, package-placement, version-package, and reviewer relationships'
);
select ok(
  exists (
    select 1
    from pg_catalog.pg_constraint as constraint_row
    where constraint_row.conrelid =
        'public.artwork_review_decisions'::regclass
      and constraint_row.conname =
        'artwork_review_decisions_version_key'
      and constraint_row.contype = 'u'
  ),
  'one authoritative decision is enforced per version'
);
select ok(
  exists (
    select 1
    from pg_catalog.pg_constraint as constraint_row
    where constraint_row.conrelid =
        'public.artwork_review_decisions'::regclass
      and constraint_row.conname =
        'artwork_review_decisions_decision_check'
      and pg_catalog.pg_get_constraintdef(constraint_row.oid)
        ~ 'request_revision'
      and pg_catalog.pg_get_constraintdef(constraint_row.oid)
        ~ 'approve'
  ),
  'decision constraint allows only the two review decisions'
);
select ok(
  exists (
    select 1
    from pg_catalog.pg_trigger as trigger_row
    where trigger_row.tgrelid =
        'public.artwork_review_decisions'::regclass
      and trigger_row.tgname =
        'artwork_review_decisions_reject_mutation'
      and not trigger_row.tgisinternal
  ),
  'review decisions have the immutable mutation trigger'
);
select has_function(
  'public',
  'review_current_artwork_version',
  array['uuid', 'uuid', 'uuid', 'text', 'text'],
  'review RPC has the exact overload'
);
select function_returns(
  'public',
  'review_current_artwork_version',
  array['uuid', 'uuid', 'uuid', 'text', 'text'],
  'setof record',
  'review RPC returns an authoritative record'
);
select is(
  (
    select jsonb_build_object(
      'names', to_jsonb(routine.proargnames[6:10]),
      'types', (
        select jsonb_agg(
          pg_catalog.format_type(type_oid, null)
          order by ordinal
        )
        from unnest(routine.proallargtypes[6:10])
          with ordinality as output_type(type_oid, ordinal)
      )
    )
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.review_current_artwork_version(uuid,uuid,uuid,text,text)'::regprocedure
  ),
  jsonb_build_object(
    'names',
    to_jsonb(array[
      'review_decision_id',
      'artwork_version_id',
      'decision',
      'artwork_status',
      'replayed'
    ]::text[]),
    'types',
    to_jsonb(array[
      'uuid',
      'uuid',
      'text',
      'text',
      'boolean'
    ]::text[])
  ),
  'review RPC return names and types are exact'
);
select is_definer(
  'public',
  'review_current_artwork_version',
  array['uuid', 'uuid', 'uuid', 'text', 'text'],
  'review RPC is security definer'
);
select is(
  (
    select routine.proconfig
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.review_current_artwork_version(uuid,uuid,uuid,text,text)'::regprocedure
  ),
  array['search_path=""']::text[],
  'review RPC has an empty search path'
);
select ok(
  (
    select owner_role.rolname = 'postgres'
      and owner_role.rolbypassrls
    from pg_catalog.pg_proc as routine
    join pg_catalog.pg_roles as owner_role
      on owner_role.oid = routine.proowner
    where routine.oid =
      'public.review_current_artwork_version(uuid,uuid,uuid,text,text)'::regprocedure
  ),
  'review RPC deliberately uses the BYPASSRLS database owner'
);
select ok(
  not has_function_privilege(
    'public',
    'public.review_current_artwork_version(uuid,uuid,uuid,text,text)',
    'EXECUTE'
  ),
  'PUBLIC cannot execute the review RPC'
);
select function_privs_are(
  'public',
  'review_current_artwork_version',
  array['uuid', 'uuid', 'uuid', 'text', 'text'],
  'anon',
  array[]::text[],
  'anon cannot execute the review RPC'
);
select function_privs_are(
  'public',
  'review_current_artwork_version',
  array['uuid', 'uuid', 'uuid', 'text', 'text'],
  'authenticated',
  array['EXECUTE'],
  'authenticated alone can execute the review RPC'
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
  'review decisions add no Storage policy'
);

-- Tenant, role, assignment, placement, package, version, asset, and Storage
-- fixtures. Each mutation case has its own placement serialization boundary.
insert into auth.users(
  id, email, encrypted_password, raw_user_meta_data, created_at, updated_at
)
select
  ('14000000-0000-0000-0000-' || lpad(number::text, 12, '0'))::uuid,
  'review-' || number || '@example.com',
  'x',
  '{}',
  now(),
  now()
from generate_series(1, 13) as series(number);

insert into public.organizations(id, name) values
  ('24000000-0000-0000-0000-000000000001', 'Review A'),
  ('24000000-0000-0000-0000-000000000002', 'Review B');

insert into public.organization_memberships(
  id, organization_id, user_id, role, status
) values
  ('34000000-0000-0000-0000-000000000001','24000000-0000-0000-0000-000000000001','14000000-0000-0000-0000-000000000001','owner','active'),
  ('34000000-0000-0000-0000-000000000002','24000000-0000-0000-0000-000000000001','14000000-0000-0000-0000-000000000002','administrator','active'),
  ('34000000-0000-0000-0000-000000000003','24000000-0000-0000-0000-000000000001','14000000-0000-0000-0000-000000000003','sales_manager','active'),
  ('34000000-0000-0000-0000-000000000004','24000000-0000-0000-0000-000000000001','14000000-0000-0000-0000-000000000004','designer','active'),
  ('34000000-0000-0000-0000-000000000005','24000000-0000-0000-0000-000000000001','14000000-0000-0000-0000-000000000005','salesperson','active'),
  ('34000000-0000-0000-0000-000000000006','24000000-0000-0000-0000-000000000001','14000000-0000-0000-0000-000000000006','salesperson','active'),
  ('34000000-0000-0000-0000-000000000007','24000000-0000-0000-0000-000000000001','14000000-0000-0000-0000-000000000007','salesperson','active'),
  ('34000000-0000-0000-0000-000000000008','24000000-0000-0000-0000-000000000001','14000000-0000-0000-0000-000000000008','finance','active'),
  ('34000000-0000-0000-0000-000000000009','24000000-0000-0000-0000-000000000001','14000000-0000-0000-0000-000000000009','advertiser','active'),
  ('34000000-0000-0000-0000-000000000010','24000000-0000-0000-0000-000000000002','14000000-0000-0000-0000-000000000010','owner','active'),
  ('34000000-0000-0000-0000-000000000011','24000000-0000-0000-0000-000000000001','14000000-0000-0000-0000-000000000011','owner','active'),
  ('34000000-0000-0000-0000-000000000012','24000000-0000-0000-0000-000000000001','14000000-0000-0000-0000-000000000012','owner','archived'),
  ('34000000-0000-0000-0000-000000000013','24000000-0000-0000-0000-000000000001','14000000-0000-0000-0000-000000000013','owner','active');

insert into public.profiles(
  id, normalized_email, active_organization_id, status
)
select
  ('14000000-0000-0000-0000-' || lpad(number::text, 12, '0'))::uuid,
  'review-' || number || '@example.com',
  case
    when number = 10 then '24000000-0000-0000-0000-000000000002'::uuid
    when number = 13 then '24000000-0000-0000-0000-000000000002'::uuid
    else '24000000-0000-0000-0000-000000000001'::uuid
  end,
  case when number = 11 then 'archived' else 'active' end::public.record_status
from generate_series(1, 13) as series(number);

insert into public.advertisers(
  id, organization_id, name, normalized_name, category
) values
  ('44000000-0000-0000-0000-000000000001','24000000-0000-0000-0000-000000000001','Review Advertiser','review advertiser','Retail'),
  ('44000000-0000-0000-0000-000000000002','24000000-0000-0000-0000-000000000002','Foreign Advertiser','foreign advertiser','Retail');

insert into public.campaigns(
  id, organization_id, name, territory, product_type, currency,
  publication_date, sales_deadline, artwork_deadline, proof_deadline,
  print_deadline, mailing_quantity, estimated_printing_cost_cents,
  estimated_postage_cost_cents, configured_slot_count,
  standard_slot_price_cents, category_exclusivity_enabled, status
) values
  ('54000000-0000-0000-0000-000000000001','24000000-0000-0000-0000-000000000001','Review Campaign','A','Postcard','USD','2028-08-05','2028-08-01','2028-08-02','2028-08-03','2028-08-04',100,0,0,20,10000,false,'selling'),
  ('54000000-0000-0000-0000-000000000002','24000000-0000-0000-0000-000000000002','Foreign Campaign','B','Postcard','USD','2028-08-05','2028-08-01','2028-08-02','2028-08-03','2028-08-04',100,0,0,1,10000,false,'selling');

insert into public.campaign_slots(
  id, organization_id, campaign_id, identifier, side_or_section,
  status, standard_price_cents, currency
)
select
  ('64000000-0000-0000-0000-' || lpad(number::text, 12, '0'))::uuid,
  '24000000-0000-0000-0000-000000000001',
  '54000000-0000-0000-0000-000000000001',
  'Review ' || number,
  'Panel',
  'reserved',
  10000,
  'USD'
from generate_series(1, 16) as series(number);

insert into public.opportunities(
  id, organization_id, advertiser_id, campaign_id,
  assigned_membership_id, stage
) values (
  '74000000-0000-0000-0000-000000000001',
  '24000000-0000-0000-0000-000000000001',
  '44000000-0000-0000-0000-000000000001',
  '54000000-0000-0000-0000-000000000001',
  '34000000-0000-0000-0000-000000000006',
  'reserved'
);

insert into public.placements(
  id, organization_id, campaign_id, campaign_slot_id, advertiser_id,
  opportunity_id, assigned_membership_id, status, sale_price_cents,
  currency, category, artwork_status
)
select
  ('84000000-0000-0000-0000-' || lpad(number::text, 12, '0'))::uuid,
  '24000000-0000-0000-0000-000000000001',
  '54000000-0000-0000-0000-000000000001',
  ('64000000-0000-0000-0000-' || lpad(number::text, 12, '0'))::uuid,
  '44000000-0000-0000-0000-000000000001',
  '74000000-0000-0000-0000-000000000001',
  '34000000-0000-0000-0000-000000000005',
  case when number = 12 then 'canceled' else 'reserved' end::public.placement_status,
  10000,
  'USD',
  'Retail',
  case when number = 15 then 'requested' else 'received' end::public.artwork_status
from generate_series(1, 16) as series(number);

-- Placement 13 deliberately has no package.
insert into public.artwork_packages(
  id, organization_id, placement_id, requirement_summary,
  required_asset_count, due_at, requested_by_membership_id
)
select
  ('94000000-0000-0000-0000-' || lpad(number::text, 12, '0'))::uuid,
  '24000000-0000-0000-0000-000000000001',
  ('84000000-0000-0000-0000-' || lpad(number::text, 12, '0'))::uuid,
  'Review exact current artwork',
  case when number = 11 then 2 else 1 end,
  now() + interval '1 day',
  '34000000-0000-0000-0000-000000000001'
from generate_series(1, 16) as series(number)
where number <> 13;

insert into public.artwork_versions(
  id, organization_id, artwork_package_id, version_number,
  submission_source, submitted_by_membership_id
)
select
  ('a4000000-0000-0000-0000-' || lpad(number::text, 12, '0'))::uuid,
  '24000000-0000-0000-0000-000000000001',
  ('94000000-0000-0000-0000-' || lpad(number::text, 12, '0'))::uuid,
  1,
  'staff_entered',
  '34000000-0000-0000-0000-000000000001'
from generate_series(1, 16) as series(number)
where number <> 13;

update public.artwork_packages as package
set current_version_id =
  ('a4000000-0000-0000-0000-' ||
    right(package.id::text, 12))::uuid
where package.placement_id <>
  '84000000-0000-0000-0000-000000000014';

insert into public.artwork_assets(
  id, organization_id, artwork_version_id, asset_role, storage_bucket,
  storage_object_path, original_filename, mime_type, byte_size
)
select
  ('b4000000-0000-0000-0000-' || lpad(number::text, 12, '0'))::uuid,
  '24000000-0000-0000-0000-000000000001',
  ('a4000000-0000-0000-0000-' || lpad(number::text, 12, '0'))::uuid,
  'primary',
  'artwork-assets',
  'reviews/' || number || '.png',
  'review-' || number || '.png',
  'image/png',
  100
from generate_series(1, 16) as series(number)
where number not in (13, 14);

insert into storage.objects(bucket_id, name, metadata)
select
  'artwork-assets',
  'reviews/' || number || '.png',
  case
    when number = 9 then '{"size":101,"mimetype":"image/png"}'::jsonb
    when number = 10 then '{"size":"1e2","mimetype":7}'::jsonb
    else '{"size":100,"mimetype":"IMAGE/PNG"}'::jsonb
  end
from generate_series(1, 16) as series(number)
where number not in (8, 13, 14);

insert into storage.objects(bucket_id, name, metadata) values
  (
    'artwork-assets',
    'reviews/wrong-8.png',
    '{"size":100,"mimetype":"image/png"}'
  );

insert into public.artwork_versions(
  id, organization_id, artwork_package_id, version_number,
  submission_source, submitted_by_membership_id
) values (
  'a5000000-0000-0000-0000-000000000007',
  '24000000-0000-0000-0000-000000000001',
  '94000000-0000-0000-0000-000000000007',
  2,
  'staff_entered',
  '34000000-0000-0000-0000-000000000001'
);

-- Direct authenticated mutation is unavailable; owner-level mutation is
-- still stopped by the immutable trigger.
grant select on public.placements,public.opportunities to authenticated;
create policy test_legacy_placements_read on public.placements for select to authenticated using(public.is_internal_org_member(organization_id));
create policy test_legacy_opportunities_read on public.opportunities for select to authenticated using(public.is_internal_org_member(organization_id));
set local role authenticated;
select throws_ok(
  $$insert into public.artwork_review_decisions(
      organization_id, placement_id, artwork_package_id,
      artwork_version_id, reviewing_membership_id, decision
    ) values (
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000016',
      '94000000-0000-0000-0000-000000000016',
      'a4000000-0000-0000-0000-000000000016',
      '34000000-0000-0000-0000-000000000001',
      'approve'
    )$$,
  '42501',
  'permission denied for table artwork_review_decisions',
  'authenticated cannot directly insert a review decision'
);
select throws_ok(
  $$update public.artwork_review_decisions set notes = 'changed'$$,
  '42501',
  'permission denied for table artwork_review_decisions',
  'authenticated cannot directly update review decisions'
);
select throws_ok(
  $$delete from public.artwork_review_decisions$$,
  '42501',
  'permission denied for table artwork_review_decisions',
  'authenticated cannot directly delete review decisions'
);
reset role;

-- Authentication, input, state, stale locator, and generic lockdown.
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000001',
      'a4000000-0000-0000-0000-000000000001',
      'approve', null
    )$$,
  '28000', 'AUTH_REQUIRED',
  'review requires authentication'
);

set local role authenticated;
set local "request.jwt.claim.sub" =
  '14000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000016',
      'a4000000-0000-0000-0000-000000000016',
      'unknown', null
    )$$,
  '22023', 'ARTWORK_REVIEW_INVALID',
  'unknown decision is rejected'
);
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000016',
      'a4000000-0000-0000-0000-000000000016',
      'APPROVE', null
    )$$,
  '22023', 'ARTWORK_REVIEW_INVALID',
  'case-variant decisions are rejected without normalization'
);
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000016',
      'a4000000-0000-0000-0000-000000000016',
      ' approve ', null
    )$$,
  '22023', 'ARTWORK_REVIEW_INVALID',
  'whitespace-padded decisions are rejected without normalization'
);
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000016',
      'a4000000-0000-0000-0000-000000000016',
      null, null
    )$$,
  '22023', 'ARTWORK_REVIEW_INVALID',
  'null decisions are rejected'
);
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000016',
      'a4000000-0000-0000-0000-000000000016',
      'request_revision',
      chr(65279) || chr(160) || E'\n\t\r' || chr(12288)
    )$$,
  '22023', 'ARTWORK_REVIEW_INVALID',
  'all-whitespace revision explanation is rejected'
);
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000016',
      'a4000000-0000-0000-0000-000000000016',
      'request_revision', null
    )$$,
  '22023', 'ARTWORK_REVIEW_INVALID',
  'null revision explanation is rejected'
);
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000016',
      'a4000000-0000-0000-0000-000000000016',
      'approve', repeat('x', 2001)
    )$$,
  '22023', 'ARTWORK_REVIEW_INVALID',
  'over-limit review notes are rejected'
);
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000016',
      'a4000000-0000-0000-0000-000000000016',
      'request_revision', repeat('界', 2001)
    )$$,
  '22023', 'ARTWORK_REVIEW_INVALID',
  'over-limit Unicode revision notes are rejected'
);
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000016',
      'not-a-uuid',
      'approve', null
    )$$,
  '22P02', null,
  'malformed expected version is rejected at the uuid type boundary'
);
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000007',
      'a5000000-0000-0000-0000-000000000007',
      'approve', null
    )$$,
  '55000', 'ARTWORK_REVIEW_STATE_CONFLICT',
  'historical noncurrent expected version is rejected'
);
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000013',
      'a4000000-0000-0000-0000-000000000013',
      'approve', null
    )$$,
  '55000', 'ARTWORK_REVIEW_STATE_CONFLICT',
  'missing package is rejected'
);
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000014',
      'a4000000-0000-0000-0000-000000000014',
      'approve', null
    )$$,
  '55000', 'ARTWORK_VERSION_STATE_CONFLICT',
  'null current pointer is rejected'
);
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000015',
      'a4000000-0000-0000-0000-000000000015',
      'approve', null
    )$$,
  '55000', 'ARTWORK_REVIEW_STATE_CONFLICT',
  'wrong artwork status is rejected'
);
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000012',
      'a4000000-0000-0000-0000-000000000012',
      'approve', null
    )$$,
  '55000', 'PLACEMENT_CANCELED',
  'canceled placement is rejected'
);
select throws_ok(
  $$select * from public.transition_artwork_status(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000016',
      'revision_required'
    )$$,
  '55000', 'ARTWORK_REVIEW_REQUIRED',
  'generic transition cannot request a revision'
);
select throws_ok(
  $$select * from public.transition_artwork_status(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000016',
      'approved'
    )$$,
  '55000', 'ARTWORK_REVIEW_REQUIRED',
  'generic transition cannot approve artwork'
);
reset role;

-- Denied role/context matrix. All use a fully valid untouched placement.
create temporary table denied_review_actors(
  actor_user_id uuid,
  decision text,
  label text
);
insert into denied_review_actors values
  ('14000000-0000-0000-0000-000000000007','request_revision','unassigned Salesperson cannot request revision'),
  ('14000000-0000-0000-0000-000000000003','approve','Sales Manager cannot approve'),
  ('14000000-0000-0000-0000-000000000004','approve','Designer cannot approve'),
  ('14000000-0000-0000-0000-000000000005','approve','assigned Salesperson cannot approve'),
  ('14000000-0000-0000-0000-000000000008','request_revision','Finance cannot review'),
  ('14000000-0000-0000-0000-000000000009','request_revision','Advertiser cannot review'),
  ('14000000-0000-0000-0000-000000000010','request_revision','foreign organization member cannot review'),
  ('14000000-0000-0000-0000-000000000011','request_revision','inactive profile cannot review'),
  ('14000000-0000-0000-0000-000000000012','request_revision','inactive membership cannot review'),
  ('14000000-0000-0000-0000-000000000013','request_revision','wrong active organization cannot review');

grant select on denied_review_actors to authenticated;

set local role authenticated;
select throws_ok(
  format(
    $case$with auth_context as (
      select set_config('request.jwt.claim.sub', %L, true)
    )
    select *
      from public.review_current_artwork_version(
        (select '24000000-0000-0000-0000-000000000001'::uuid from auth_context),
        '84000000-0000-0000-0000-000000000016',
        'a4000000-0000-0000-0000-000000000016',
        %L,
        case when %L = 'request_revision' then 'Explain' else null end
      )$case$,
    actor_user_id::text,
    decision,
    decision
  ),
  '42501',
  'NOT_AUTHORIZED',
  label
)
from denied_review_actors;
reset role;

-- Allowed revision matrix and allowed approval matrix.
create temporary table allowed_revision_cases(
  placement_number integer,
  actor_user_id uuid,
  label text
);
insert into allowed_revision_cases values
  (1,'14000000-0000-0000-0000-000000000001','Owner may request revision'),
  (3,'14000000-0000-0000-0000-000000000003','Sales Manager may request revision'),
  (4,'14000000-0000-0000-0000-000000000004','Designer may request revision'),
  (5,'14000000-0000-0000-0000-000000000005','placement-assigned Salesperson may request revision'),
  (6,'14000000-0000-0000-0000-000000000006','opportunity-assigned Salesperson may request revision');

grant select on allowed_revision_cases to authenticated;

set local role authenticated;
select lives_ok(
  format(
    $case$with auth_context as (
      select set_config('request.jwt.claim.sub', %L, true)
    )
    select *
    from public.review_current_artwork_version(
      (select '24000000-0000-0000-0000-000000000001'::uuid from auth_context),
      %L,
      %L,
      'request_revision',
      chr(65279) || chr(160)
        || E'\n\tPlease adjust café 世界\nversion ' || %s || E'.\r\t'
        || chr(12288)
    )$case$,
    actor_user_id::text,
    ('84000000-0000-0000-0000-' ||
      lpad(placement_number::text, 12, '0'))::uuid,
    ('a4000000-0000-0000-0000-' ||
      lpad(placement_number::text, 12, '0'))::uuid,
    placement_number
  ),
  label
)
from allowed_revision_cases
order by placement_number;

select lives_ok(
  $$with auth_context as (
      select set_config(
        'request.jwt.claim.sub',
        '14000000-0000-0000-0000-000000000001',
        true
      )
    )
    select *
    from public.review_current_artwork_version(
      (select '24000000-0000-0000-0000-000000000001'::uuid from auth_context),
      '84000000-0000-0000-0000-000000000002',
      'a4000000-0000-0000-0000-000000000002',
      'approve',
      chr(65279) || chr(160) || E'\n\t\r' || chr(12288)
    )$$,
  'Owner may approve exact valid Storage objects'
);
select lives_ok(
  $$with auth_context as (
      select set_config(
        'request.jwt.claim.sub',
        '14000000-0000-0000-0000-000000000002',
        true
      )
    )
    select *
    from public.review_current_artwork_version(
      (select '24000000-0000-0000-0000-000000000001'::uuid from auth_context),
      '84000000-0000-0000-0000-000000000007',
      'a4000000-0000-0000-0000-000000000007',
      'approve',
      chr(65279) || E'\n' || repeat('界', 2000) || E'\t' || chr(12288)
    )$$,
  'Administrator may approve exact valid Storage objects'
);
reset role;

select results_eq(
  $$select
      placement.id,
      placement.artwork_status::text,
      review.decision,
      review.notes
    from public.placements as placement
    join public.artwork_review_decisions as review
      on review.placement_id = placement.id
    where placement.id in (
      '84000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000002'
    )
    order by placement.id$$,
  $$values
    ('84000000-0000-0000-0000-000000000001'::uuid,'revision_required'::text,'request_revision'::text,E'Please adjust café 世界\nversion 1.'::text),
    ('84000000-0000-0000-0000-000000000002'::uuid,'approved'::text,'approve'::text,null::text)$$,
  'first executions record exact version decisions, normalize notes, and transition status'
);
select results_eq(
  $$select length(notes), notes = repeat('界', 2000)
    from public.artwork_review_decisions
    where placement_id =
      '84000000-0000-0000-0000-000000000007'$$,
  $$values (2000, true)$$,
  'exactly 2,000 Unicode characters survive boundary whitespace normalization'
);
select results_eq(
  $$select event_type, count(*)
    from public.audit_events
    where entity_id in (
      '84000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000002'
    )
      or entity_id in (
        select id
        from public.artwork_review_decisions
        where placement_id in (
          '84000000-0000-0000-0000-000000000001',
          '84000000-0000-0000-0000-000000000002'
        )
      )
    group by event_type
    order by event_type$$,
  $$values
    ('artwork.review_decision_recorded'::text,2::bigint),
    ('placement.artwork_status_changed'::text,2::bigint)$$,
  'each first execution writes exactly one status and one decision audit'
);
select results_eq(
  $$select
      event.actor_user_id,
      event.details
    from public.audit_events as event
    join public.artwork_review_decisions as review
      on event.entity_id = review.id
    where review.placement_id =
      '84000000-0000-0000-0000-000000000001'
      and event.event_type = 'artwork.review_decision_recorded'$$,
  $$values (
      '14000000-0000-0000-0000-000000000001'::uuid,
      jsonb_build_object(
        'placement_id',
          '84000000-0000-0000-0000-000000000001'::uuid,
        'artwork_package_id',
          '94000000-0000-0000-0000-000000000001'::uuid,
        'artwork_version_id',
          'a4000000-0000-0000-0000-000000000001'::uuid,
        'decision', 'request_revision',
        'reviewing_membership_id',
          '34000000-0000-0000-0000-000000000001'::uuid,
        'notes', E'Please adjust café 世界\nversion 1.'
      )
    )$$,
  'review audit records exact relationships, actor membership, and normalized notes'
);
select ok(
  not exists (
    select 1
    from public.audit_events as event
    where event.event_type in (
      'placement.artwork_status_changed',
      'artwork.review_decision_recorded'
    )
      and event.details ?| array[
        'storage_bucket',
        'storage_object_path',
        'storage_metadata',
        'signed_url',
        'sql'
      ]
  ),
  'review audits contain no Storage locator, metadata, signed URL, or SQL'
);

-- Review history uses the accepted artwork read matrix, including both
-- assignment routes, while finance, advertisers, and foreign tenants see none.
set local role authenticated;
set local "request.jwt.claim.sub" =
  '14000000-0000-0000-0000-000000000004';
select results_eq(
  $$select count(*) from public.artwork_review_decisions
    where placement_id =
      '84000000-0000-0000-0000-000000000001'$$,
  array[1::bigint],
  'Designer may read authorized review history'
);
set local "request.jwt.claim.sub" =
  '14000000-0000-0000-0000-000000000005';
select results_eq(
  $$select count(*) from public.artwork_review_decisions
    where placement_id =
      '84000000-0000-0000-0000-000000000001'$$,
  array[1::bigint],
  'placement-assigned Salesperson may read review history'
);
set local "request.jwt.claim.sub" =
  '14000000-0000-0000-0000-000000000006';
select results_eq(
  $$select count(*) from public.artwork_review_decisions
    where placement_id =
      '84000000-0000-0000-0000-000000000001'$$,
  array[1::bigint],
  'opportunity-assigned Salesperson may read review history'
);
set local "request.jwt.claim.sub" =
  '14000000-0000-0000-0000-000000000008';
select results_eq(
  $$select count(*) from public.artwork_review_decisions$$,
  array[0::bigint],
  'Finance gains no review history'
);
set local "request.jwt.claim.sub" =
  '14000000-0000-0000-0000-000000000009';
select results_eq(
  $$select count(*) from public.artwork_review_decisions$$,
  array[0::bigint],
  'Advertiser gains no review history'
);
set local "request.jwt.claim.sub" =
  '14000000-0000-0000-0000-000000000010';
select results_eq(
  $$select count(*) from public.artwork_review_decisions$$,
  array[0::bigint],
  'foreign organization cannot read review history'
);
set local "request.jwt.claim.sub" =
  '14000000-0000-0000-0000-000000000011';
select results_eq(
  $$select count(*) from public.artwork_review_decisions$$,
  array[0::bigint],
  'inactive profile cannot read review history'
);
set local "request.jwt.claim.sub" =
  '14000000-0000-0000-0000-000000000012';
select results_eq(
  $$select count(*) from public.artwork_review_decisions$$,
  array[0::bigint],
  'inactive membership cannot read review history'
);
reset role;

-- Exact replay for both decisions is read-only.
create temporary view replay_state_current as
select
  (
    select jsonb_agg(to_jsonb(review) order by review.id)
    from public.artwork_review_decisions as review
    where review.placement_id in (
      '84000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000002'
    )
  ) as decision_rows,
  (
    select jsonb_agg(to_jsonb(placement) order by placement.id)
    from public.placements as placement
    where placement.id in (
      '84000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000002'
    )
  ) as placement_rows,
  (
    select jsonb_agg(to_jsonb(package) order by package.id)
    from public.artwork_packages as package
    where package.placement_id in (
      '84000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000002'
    )
  ) as package_rows,
  (
    select jsonb_agg(to_jsonb(version) order by version.id)
    from public.artwork_versions as version
    join public.artwork_packages as package
      on package.id = version.artwork_package_id
    where package.placement_id in (
      '84000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000002'
    )
  ) as version_rows,
  (
    select jsonb_agg(to_jsonb(asset) order by asset.id)
    from public.artwork_assets as asset
    join public.artwork_versions as version
      on version.id = asset.artwork_version_id
    join public.artwork_packages as package
      on package.id = version.artwork_package_id
    where package.placement_id in (
      '84000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000002'
    )
  ) as asset_rows,
  (
    select coalesce(jsonb_agg(to_jsonb(intake) order by intake.id), '[]')
    from public.artwork_asset_intakes as intake
    where intake.placement_id in (
      '84000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000002'
    )
  ) as intake_rows,
  (
    select jsonb_agg(to_jsonb(object) order by object.id)
    from storage.objects as object
    where (object.bucket_id, object.name) in (
      ('artwork-assets', 'reviews/1.png'),
      ('artwork-assets', 'reviews/2.png')
    )
  ) as storage_rows,
  (
    select jsonb_agg(to_jsonb(event) order by event.id)
    from public.audit_events as event
    where event.entity_id in (
      '84000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000002'
    )
      or event.entity_id in (
        select review.id
        from public.artwork_review_decisions as review
        where review.placement_id in (
          '84000000-0000-0000-0000-000000000001',
          '84000000-0000-0000-0000-000000000002'
        )
      )
  ) as audit_rows;

create temporary table replay_before as
select * from replay_state_current;

set local role authenticated;
set local "request.jwt.claim.sub" =
  '14000000-0000-0000-0000-000000000004';
select results_eq(
  $$select *
    from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000001',
      'a4000000-0000-0000-0000-000000000001',
      'request_revision',
      E'Please adjust café 世界\nversion 1.'
    )$$,
  $$select
      id,
      artwork_version_id,
      decision,
      'revision_required'::text,
      true
    from public.artwork_review_decisions
    where placement_id =
      '84000000-0000-0000-0000-000000000001'$$,
  'a different currently authorized reviewer gets the original exact revision decision as a replay'
);
set local "request.jwt.claim.sub" =
  '14000000-0000-0000-0000-000000000001';
select results_eq(
  $$select *
    from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000002',
      'a4000000-0000-0000-0000-000000000002',
      'approve',
      null
    )$$,
  $$select
      id,
      artwork_version_id,
      decision,
      'approved'::text,
      true
    from public.artwork_review_decisions
    where placement_id =
      '84000000-0000-0000-0000-000000000002'$$,
  'exact approval replay returns the original authoritative row'
);
set local "request.jwt.claim.sub" =
  '14000000-0000-0000-0000-000000000004';
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000001',
      'a4000000-0000-0000-0000-000000000001',
      'request_revision',
      'Changed explanation'
    )$$,
  '55000', 'ARTWORK_REVIEW_STATE_CONFLICT',
  'cross-actor replay with changed notes is rejected'
);
set local "request.jwt.claim.sub" =
  '14000000-0000-0000-0000-000000000002';
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000001',
      'a4000000-0000-0000-0000-000000000001',
      'approve',
      null
    )$$,
  '55000', 'ARTWORK_REVIEW_STATE_CONFLICT',
  'cross-actor replay with a conflicting decision is rejected'
);
reset role;

select results_eq(
  $$select * from replay_state_current$$,
  $$select * from replay_before$$,
  'exact replay preserves full decision, status, pointer, version, asset, intake, Storage, and audit snapshots'
);

select throws_ok(
  $probe$do $body$
  begin
    insert into public.artwork_versions(
      id, organization_id, artwork_package_id, version_number,
      submission_source, submitted_by_membership_id
    ) values (
      'a5000000-0000-0000-0000-000000000001',
      '24000000-0000-0000-0000-000000000001',
      '94000000-0000-0000-0000-000000000001',
      2,
      'staff_entered',
      '34000000-0000-0000-0000-000000000001'
    );
    update public.artwork_packages
    set current_version_id =
      'a5000000-0000-0000-0000-000000000001'
    where id = '94000000-0000-0000-0000-000000000001';
    perform set_config(
      'request.jwt.claim.sub',
      '14000000-0000-0000-0000-000000000001',
      true
    );
    perform *
    from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000001',
      'a4000000-0000-0000-0000-000000000001',
      'request_revision',
      E'Please adjust café 世界\nversion 1.'
    );
  end
  $body$$probe$,
  '55000', 'ARTWORK_REVIEW_STATE_CONFLICT',
  'replay is rejected when the package current pointer changed'
);
select throws_ok(
  $probe$do $body$
  begin
    update public.placements
    set artwork_status = 'print_ready'
    where id = '84000000-0000-0000-0000-000000000002';
    perform set_config(
      'request.jwt.claim.sub',
      '14000000-0000-0000-0000-000000000001',
      true
    );
    perform *
    from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000002',
      'a4000000-0000-0000-0000-000000000002',
      'approve',
      null
    );
  end
  $body$$probe$,
  '55000', 'ARTWORK_REVIEW_STATE_CONFLICT',
  'replay is rejected when placement advanced beyond target status'
);
select throws_ok(
  $probe$do $body$
  begin
    update public.placements
    set assigned_membership_id =
      '34000000-0000-0000-0000-000000000007'
    where id = '84000000-0000-0000-0000-000000000005';
    perform set_config(
      'request.jwt.claim.sub',
      '14000000-0000-0000-0000-000000000005',
      true
    );
    perform *
    from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000005',
      'a4000000-0000-0000-0000-000000000005',
      'request_revision',
      E'Please adjust café 世界\nversion 5.'
    );
  end
  $body$$probe$,
  '42501', 'NOT_AUTHORIZED',
  'replay is rejected after current caller assignment is revoked'
);
select throws_ok(
  $probe$do $body$
  begin
    insert into public.artwork_review_decisions(
      organization_id, placement_id, artwork_package_id,
      artwork_version_id, reviewing_membership_id, decision
    ) values (
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000016',
      '94000000-0000-0000-0000-000000000016',
      'a4000000-0000-0000-0000-000000000016',
      '34000000-0000-0000-0000-000000000001',
      'approve'
    );
    perform set_config(
      'request.jwt.claim.sub',
      '14000000-0000-0000-0000-000000000001',
      true
    );
    perform *
    from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000016',
      'a4000000-0000-0000-0000-000000000016',
      'request_revision',
      'Conflicting review.'
    );
  end
  $body$$probe$,
  '55000', 'ARTWORK_REVIEW_STATE_CONFLICT',
  'an existing conflicting decision is rejected atomically'
);

-- Approval Storage verification and revision behavior with bad Storage.
set local role authenticated;
set local "request.jwt.claim.sub" =
  '14000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000008',
      'a4000000-0000-0000-0000-000000000008',
      'approve', null
    )$$,
  '55000', 'ARTWORK_UPLOAD_NOT_FOUND',
  'approval rejects a missing exact path even when a wrong-path object exists'
);
select lives_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000008',
      'a4000000-0000-0000-0000-000000000008',
      'request_revision', 'The file is missing.'
    )$$,
  'revision request succeeds when the Storage object is missing'
);
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000009',
      'a4000000-0000-0000-0000-000000000009',
      'approve', null
    )$$,
  '55000', 'ARTWORK_UPLOAD_METADATA_MISMATCH',
  'approval rejects a Storage size mismatch'
);
select lives_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000009',
      'a4000000-0000-0000-0000-000000000009',
      'request_revision', 'The uploaded size is wrong.'
    )$$,
  'revision request succeeds with mismatched Storage metadata'
);
update storage.objects
set metadata = '{"mimetype":"image/png"}'
where bucket_id = 'artwork-assets'
  and name = 'reviews/10.png';
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000010',
      'a4000000-0000-0000-0000-000000000010',
      'approve', null
    )$$,
  '55000', 'ARTWORK_UPLOAD_METADATA_MISMATCH',
  'approval rejects absent Storage size metadata'
);
update storage.objects
set metadata = '{"size":"1e2","mimetype":"image/png"}'
where bucket_id = 'artwork-assets'
  and name = 'reviews/10.png';
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000010',
      'a4000000-0000-0000-0000-000000000010',
      'approve', null
    )$$,
  '55000', 'ARTWORK_UPLOAD_METADATA_MISMATCH',
  'approval rejects malformed Storage size metadata'
);
update storage.objects
set metadata = '{"size":100.0,"mimetype":"image/png"}'
where bucket_id = 'artwork-assets'
  and name = 'reviews/10.png';
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000010',
      'a4000000-0000-0000-0000-000000000010',
      'approve', null
    )$$,
  '55000', 'ARTWORK_UPLOAD_METADATA_MISMATCH',
  'approval rejects decimal Storage size metadata'
);
update storage.objects
set metadata =
  '{"size":"9999999999999999999","mimetype":"image/png"}'
where bucket_id = 'artwork-assets'
  and name = 'reviews/10.png';
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000010',
      'a4000000-0000-0000-0000-000000000010',
      'approve', null
    )$$,
  '55000', 'ARTWORK_UPLOAD_METADATA_MISMATCH',
  'approval safely rejects overflowing Storage size metadata'
);
update storage.objects
set metadata = '{"size":100}'
where bucket_id = 'artwork-assets'
  and name = 'reviews/10.png';
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000010',
      'a4000000-0000-0000-0000-000000000010',
      'approve', null
    )$$,
  '55000', 'ARTWORK_UPLOAD_METADATA_MISMATCH',
  'approval rejects absent Storage MIME metadata'
);
update storage.objects
set metadata = '{"size":100,"mimetype":7}'
where bucket_id = 'artwork-assets'
  and name = 'reviews/10.png';
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000010',
      'a4000000-0000-0000-0000-000000000010',
      'approve', null
    )$$,
  '55000', 'ARTWORK_UPLOAD_METADATA_MISMATCH',
  'approval rejects malformed Storage MIME metadata'
);
update storage.objects
set metadata = '{"size":100,"mimetype":"image/jpeg"}'
where bucket_id = 'artwork-assets'
  and name = 'reviews/10.png';
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000010',
      'a4000000-0000-0000-0000-000000000010',
      'approve', null
    )$$,
  '55000', 'ARTWORK_UPLOAD_METADATA_MISMATCH',
  'approval rejects a normalized Storage MIME mismatch'
);
update storage.objects
set metadata = '{"size":"1e2","mimetype":7}'
where bucket_id = 'artwork-assets'
  and name = 'reviews/10.png';
select lives_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000010',
      'a4000000-0000-0000-0000-000000000010',
      'request_revision', 'The uploaded MIME is wrong.'
    )$$,
  'revision request succeeds with malformed Storage metadata'
);
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000011',
      'a4000000-0000-0000-0000-000000000011',
      'approve', null
    )$$,
  '55000', 'ARTWORK_ASSET_STATE_CONFLICT',
  'approval rejects an incomplete required asset set'
);
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000011',
      'a4000000-0000-0000-0000-000000000011',
      'request_revision', 'Incomplete asset set.'
    )$$,
  '55000', 'ARTWORK_ASSET_STATE_CONFLICT',
  'revision request also enforces immutable current asset completeness'
);
reset role;

select results_eq(
  $$select
      count(*) filter (where placement_id in (
        '84000000-0000-0000-0000-000000000008',
        '84000000-0000-0000-0000-000000000009'
      )),
      count(*) filter (where placement_id in (
        '84000000-0000-0000-0000-000000000010',
        '84000000-0000-0000-0000-000000000011'
      ))
    from public.artwork_review_decisions$$,
  $$values (2::bigint,1::bigint)$$,
  'failed approvals are atomic while revision requests record one decision'
);
select results_eq(
  $$select
      count(*)::bigint,
      count(*) filter (where metadata = '{"size":101,"mimetype":"image/png"}'::jsonb)::bigint
    from storage.objects
    where bucket_id = 'artwork-assets'
      and name like 'reviews/%'$$,
  $$values (14::bigint,1::bigint)$$,
  'review decisions never mutate Storage objects'
);

-- Force an audit failure after the decision insert and status update. The
-- enclosing RPC statement must roll both earlier writes back.
create function pg_temp.reject_placement_16_review_audit()
returns trigger
language plpgsql
as $$
begin
  if new.entity_id =
      '84000000-0000-0000-0000-000000000016'::uuid
    and new.event_type = 'placement.artwork_status_changed'
  then
    raise exception using
      errcode = 'P0001',
      message = 'FORCED_REVIEW_AUDIT_FAILURE';
  end if;
  return new;
end
$$;

create trigger force_placement_16_review_audit_failure
before insert on public.audit_events
for each row
execute function pg_temp.reject_placement_16_review_audit();

set local role authenticated;
set local "request.jwt.claim.sub" =
  '14000000-0000-0000-0000-000000000001';
select throws_ok(
  $$select * from public.review_current_artwork_version(
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000016',
      'a4000000-0000-0000-0000-000000000016',
      'approve', null
    )$$,
  'P0001', 'FORCED_REVIEW_AUDIT_FAILURE',
  'a forced downstream audit failure aborts the whole review'
);
reset role;

drop trigger force_placement_16_review_audit_failure
on public.audit_events;

select results_eq(
  $$select
      placement.artwork_status::text,
      package.current_version_id,
      (
        select count(*)
        from public.artwork_review_decisions as review
        where review.placement_id = placement.id
      ),
      (
        select count(*)
        from public.audit_events as event
        where event.entity_id = placement.id
          or event.entity_id in (
            select review.id
            from public.artwork_review_decisions as review
            where review.placement_id = placement.id
          )
      )
    from public.placements as placement
    join public.artwork_packages as package
      on package.placement_id = placement.id
    where placement.id =
      '84000000-0000-0000-0000-000000000016'$$,
  $$values (
      'received'::text,
      'a4000000-0000-0000-0000-000000000016'::uuid,
      0::bigint,
      0::bigint
    )$$,
  'forced post-decision failure leaves no decision, status, pointer, or audit write'
);

-- Immutable trigger, one-decision rule, relationship constraints, and final
-- no-partial-write checks.
select throws_ok(
  $$update public.artwork_review_decisions
    set notes = 'owner mutation'
    where placement_id =
      '84000000-0000-0000-0000-000000000001'$$,
  '55000', 'ARTWORK_REVIEW_DECISION_IMMUTABLE',
  'database owner cannot update an immutable review decision'
);
select throws_ok(
  $$delete from public.artwork_review_decisions
    where placement_id =
      '84000000-0000-0000-0000-000000000001'$$,
  '55000', 'ARTWORK_REVIEW_DECISION_IMMUTABLE',
  'database owner cannot delete an immutable review decision'
);
select throws_ok(
  $$insert into public.artwork_review_decisions(
      organization_id, placement_id, artwork_package_id,
      artwork_version_id, reviewing_membership_id, decision
    ) values (
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000002',
      '94000000-0000-0000-0000-000000000002',
      'a4000000-0000-0000-0000-000000000002',
      '34000000-0000-0000-0000-000000000001',
      'approve'
    )$$,
  '23505', null,
  'a version cannot receive a duplicate authoritative decision'
);
select throws_ok(
  $$insert into public.artwork_review_decisions(
      organization_id, placement_id, artwork_package_id,
      artwork_version_id, reviewing_membership_id, decision, notes
    ) values (
      '24000000-0000-0000-0000-000000000001',
      '84000000-0000-0000-0000-000000000016',
      '94000000-0000-0000-0000-000000000016',
      'a4000000-0000-0000-0000-000000000016',
      '34000000-0000-0000-0000-000000000001',
      'request_revision',
      chr(65279) || chr(160) || E'\n\t\r' || chr(12288)
    )$$,
  '23514', null,
  'revision decisions reject all-whitespace notes at the table boundary'
);
select results_eq(
  $$select
      count(*)::bigint,
      count(*) filter (
        where event_type = 'placement.artwork_status_changed'
      )::bigint,
      count(*) filter (
        where event_type = 'artwork.review_decision_recorded'
      )::bigint
    from public.audit_events$$,
  $$values (20::bigint,10::bigint,10::bigint)$$,
  'ten successful first decisions have exactly one atomic audit pair each'
);
select results_eq(
  $$select
      count(*)::bigint,
      count(distinct artwork_version_id)::bigint,
      count(*) filter (
        where decision = 'request_revision'
      )::bigint,
      count(*) filter (where decision = 'approve')::bigint
    from public.artwork_review_decisions$$,
  $$values (10::bigint,10::bigint,8::bigint,2::bigint)$$,
  'final review history has one decision per exact version'
);
select results_eq(
  $$select
      (select count(*) from public.artwork_versions),
      (select count(*) from public.artwork_assets),
      (select count(*) from public.artwork_asset_intakes)
    $$,
  $$values (16::bigint,14::bigint,0::bigint)$$,
  'review workflow never creates or mutates versions, assets, or intakes'
);

select * from finish();
rollback;

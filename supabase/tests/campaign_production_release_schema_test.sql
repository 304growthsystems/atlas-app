begin;
create extension if not exists pgtap;
select no_plan();

-- Exact evidence catalog contract.
select has_table(
  'public',
  'campaign_production_releases',
  'campaign production-release evidence table exists'
);
select columns_are(
  'public',
  'campaign_production_releases',
  array[
    'id',
    'organization_id',
    'campaign_id',
    'operation_id',
    'source_status',
    'target_status',
    'released_at',
    'releasing_membership_id'
  ],
  'production-release evidence columns and order are exact'
);
select col_type_is('public', 'campaign_production_releases', 'id', 'uuid', 'release id is uuid');
select col_type_is('public', 'campaign_production_releases', 'organization_id', 'uuid', 'organization id is uuid');
select col_type_is('public', 'campaign_production_releases', 'campaign_id', 'uuid', 'campaign id is uuid');
select col_type_is('public', 'campaign_production_releases', 'operation_id', 'uuid', 'operation id is uuid');
select col_type_is('public', 'campaign_production_releases', 'source_status', 'campaign_status', 'source status uses campaign enum');
select col_type_is('public', 'campaign_production_releases', 'target_status', 'campaign_status', 'target status uses campaign enum');
select col_type_is('public', 'campaign_production_releases', 'released_at', 'timestamp with time zone', 'release time is timestamptz');
select col_type_is('public', 'campaign_production_releases', 'releasing_membership_id', 'uuid', 'releasing membership id is uuid');
select col_not_null('public', 'campaign_production_releases', 'id', 'release id is required');
select col_not_null('public', 'campaign_production_releases', 'organization_id', 'organization is required');
select col_not_null('public', 'campaign_production_releases', 'campaign_id', 'campaign is required');
select col_not_null('public', 'campaign_production_releases', 'operation_id', 'operation is required');
select col_not_null('public', 'campaign_production_releases', 'source_status', 'source status is required');
select col_not_null('public', 'campaign_production_releases', 'target_status', 'target status is required');
select col_not_null('public', 'campaign_production_releases', 'released_at', 'release time is required');
select col_not_null('public', 'campaign_production_releases', 'releasing_membership_id', 'releasing membership is required');
select is(
  (
    select array_agg(attribute.attname::text order by attribute.attnum)
    from pg_catalog.pg_attribute as attribute
    join pg_catalog.pg_attrdef as definition
      on definition.adrelid = attribute.attrelid
      and definition.adnum = attribute.attnum
    where attribute.attrelid =
        'public.campaign_production_releases'::regclass
  ),
  array['id', 'released_at']::text[],
  'only database-generated release id and release time have defaults'
);
select is(
  (
    select pg_catalog.pg_get_expr(definition.adbin, definition.adrelid)
    from pg_catalog.pg_attrdef as definition
    join pg_catalog.pg_attribute as attribute
      on attribute.attrelid = definition.adrelid
      and attribute.attnum = definition.adnum
    where definition.adrelid =
        'public.campaign_production_releases'::regclass
      and attribute.attname = 'id'
  ),
  'gen_random_uuid()',
  'release id uses the repository UUID generator'
);
select is(
  (
    select pg_catalog.pg_get_expr(definition.adbin, definition.adrelid)
    from pg_catalog.pg_attrdef as definition
    join pg_catalog.pg_attribute as attribute
      on attribute.attrelid = definition.adrelid
      and attribute.attnum = definition.adnum
    where definition.adrelid =
        'public.campaign_production_releases'::regclass
      and attribute.attname = 'released_at'
  ),
  'transaction_timestamp()',
  'release time is database-generated transaction time'
);
select is(
  (
    select array_agg(constraint_row.conname::text order by constraint_row.conname)
    from pg_catalog.pg_constraint as constraint_row
    where constraint_row.conrelid =
        'public.campaign_production_releases'::regclass
      and constraint_row.contype = 'p'
  ),
  array['campaign_production_releases_pkey']::text[],
  'release primary key is exact'
);
select fk_ok(
  'public',
  'campaign_production_releases',
  array['organization_id'],
  'public',
  'organizations',
  array['id'],
  'release organization foreign key is exact'
);
select fk_ok(
  'public',
  'campaign_production_releases',
  array['organization_id', 'campaign_id'],
  'public',
  'campaigns',
  array['organization_id', 'id'],
  'release campaign foreign key is tenant-safe'
);
select fk_ok(
  'public',
  'campaign_production_releases',
  array['organization_id', 'releasing_membership_id'],
  'public',
  'organization_memberships',
  array['organization_id', 'id'],
  'release membership foreign key is tenant-safe'
);
select is(
  (
    select array_agg(constraint_row.conname::text order by constraint_row.conname)
    from pg_catalog.pg_constraint as constraint_row
    where constraint_row.conrelid =
        'public.campaign_production_releases'::regclass
      and constraint_row.contype = 'f'
  ),
  array[
    'campaign_production_releases_campaign_fk',
    'campaign_production_releases_membership_fk',
    'campaign_production_releases_organization_fk'
  ]::text[],
  'release foreign-key inventory is exact'
);
select is(
  (
    select array_agg(constraint_row.conname::text order by constraint_row.conname)
    from pg_catalog.pg_constraint as constraint_row
    where constraint_row.conrelid =
        'public.campaign_production_releases'::regclass
      and constraint_row.contype = 'u'
  ),
  array[
    'campaign_production_releases_campaign_key',
    'campaign_production_releases_operation_key'
  ]::text[],
  'campaign and replay uniqueness constraints are exact'
);
select is(
  (
    select array_agg(constraint_row.conname::text order by constraint_row.conname)
    from pg_catalog.pg_constraint as constraint_row
    where constraint_row.conrelid =
        'public.campaign_production_releases'::regclass
      and constraint_row.contype = 'c'
  ),
  array[
    'campaign_production_releases_source_status_check',
    'campaign_production_releases_target_status_check'
  ]::text[],
  'fixed release-status check constraints are exact'
);
select is(
  (
    select array_agg(index_row.indexname::text order by index_row.indexname)
    from pg_catalog.pg_indexes as index_row
    where index_row.schemaname = 'public'
      and index_row.tablename = 'campaign_production_releases'
  ),
  array[
    'campaign_production_releases_campaign_key',
    'campaign_production_releases_membership_idx',
    'campaign_production_releases_operation_key',
    'campaign_production_releases_pkey'
  ]::text[],
  'release index inventory is exact and nonredundant'
);
select index_is_unique('public', 'campaign_production_releases', 'campaign_production_releases_campaign_key', 'campaign release lookup is unique');
select index_is_unique('public', 'campaign_production_releases', 'campaign_production_releases_operation_key', 'operation replay lookup is unique');
select ok(
  not (
    select index_catalog.indisunique
    from pg_catalog.pg_index as index_catalog
    where index_catalog.indexrelid =
        'public.campaign_production_releases_membership_idx'::regclass
  ),
  'membership foreign-key support index is not spuriously unique'
);
select is(
  (
    select count(*)::integer
    from pg_catalog.pg_indexes as index_row
    where index_row.schemaname = 'public'
      and index_row.tablename = 'campaign_production_releases'
      and pg_catalog.obj_description(
        (pg_catalog.quote_ident(index_row.schemaname) || '.' ||
          pg_catalog.quote_ident(index_row.indexname))::regclass,
        'pg_class'
      ) is not null
  ),
  4,
  'every release index documents its purpose'
);

-- Immutable trigger and campaign transition defense.
select has_function('public', 'reject_campaign_production_release_mutation', array[]::text[], 'release immutability function exists');
select function_returns('public', 'reject_campaign_production_release_mutation', array[]::text[], 'trigger', 'release immutability function returns trigger');
select function_lang_is('public', 'reject_campaign_production_release_mutation', array[]::text[], 'plpgsql', 'release immutability function uses plpgsql');
select ok(not (select prosecdef from pg_catalog.pg_proc where oid='public.reject_campaign_production_release_mutation()'::regprocedure), 'release immutability function is SECURITY INVOKER');
select is((select pg_catalog.pg_get_userbyid(proowner) from pg_catalog.pg_proc where oid='public.reject_campaign_production_release_mutation()'::regprocedure), 'postgres', 'release immutability function owner is postgres');
select is((select proconfig from pg_catalog.pg_proc where oid='public.reject_campaign_production_release_mutation()'::regprocedure), array['search_path=""']::text[], 'release immutability function has empty search path');
select function_privs_are('public', 'reject_campaign_production_release_mutation', array[]::text[], 'authenticated', array[]::text[], 'authenticated cannot execute release immutability function');
select function_privs_are('public', 'reject_campaign_production_release_mutation', array[]::text[], 'anon', array[]::text[], 'anon cannot execute release immutability function');
select function_privs_are('public', 'reject_campaign_production_release_mutation', array[]::text[], 'service_role', array[]::text[], 'service role cannot execute release immutability function');
select ok(not pg_catalog.has_function_privilege('public', 'public.reject_campaign_production_release_mutation()', 'EXECUTE'), 'PUBLIC cannot execute release immutability function');
select trigger_is('public', 'campaign_production_releases', 'campaign_production_releases_reject_mutation', 'public', 'reject_campaign_production_release_mutation', 'release evidence has immutable trigger');

select has_function('public', 'require_campaign_production_release_evidence', array[]::text[], 'campaign release guard function exists');
select function_returns('public', 'require_campaign_production_release_evidence', array[]::text[], 'trigger', 'campaign release guard returns trigger');
select function_lang_is('public', 'require_campaign_production_release_evidence', array[]::text[], 'plpgsql', 'campaign release guard uses plpgsql');
select is_definer('public', 'require_campaign_production_release_evidence', array[]::text[], 'campaign release guard has an internal evidence-reading context');
select is((select pg_catalog.pg_get_userbyid(proowner) from pg_catalog.pg_proc where oid='public.require_campaign_production_release_evidence()'::regprocedure), 'postgres', 'campaign release guard owner is postgres');
select is((select proconfig from pg_catalog.pg_proc where oid='public.require_campaign_production_release_evidence()'::regprocedure), array['search_path=""']::text[], 'campaign release guard has empty search path');
select function_privs_are('public', 'require_campaign_production_release_evidence', array[]::text[], 'authenticated', array[]::text[], 'authenticated cannot execute campaign release guard');
select function_privs_are('public', 'require_campaign_production_release_evidence', array[]::text[], 'anon', array[]::text[], 'anon cannot execute campaign release guard');
select function_privs_are('public', 'require_campaign_production_release_evidence', array[]::text[], 'service_role', array[]::text[], 'service role cannot execute campaign release guard');
select ok(not pg_catalog.has_function_privilege('public', 'public.require_campaign_production_release_evidence()', 'EXECUTE'), 'PUBLIC cannot execute campaign release guard');
select trigger_is('public', 'campaigns', 'campaigns_require_production_release', 'public', 'require_campaign_production_release_evidence', 'campaigns have the production-release transition guard');

-- Internal table boundary and generic transition inventory.
select ok((select relrowsecurity from pg_catalog.pg_class where oid='public.campaign_production_releases'::regclass), 'release evidence has RLS enabled');
select policies_are('public', 'campaign_production_releases', array[]::text[], 'release evidence has zero policies');
select ok(not pg_catalog.has_table_privilege('public', 'public.campaign_production_releases', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'), 'PUBLIC has no direct release evidence privileges');
select table_privs_are('public', 'campaign_production_releases', 'anon', array[]::text[], 'anon has no direct release evidence privileges');
select table_privs_are('public', 'campaign_production_releases', 'authenticated', array[]::text[], 'authenticated has no direct release evidence privileges');
select table_privs_are('public', 'campaign_production_releases', 'service_role', array[]::text[], 'service role has no direct release evidence privileges');
select table_privs_are('public', 'campaigns', 'authenticated', array[]::text[], 'authenticated has no whole-table campaign grant');

select has_function('public', 'transition_campaign_status', array['uuid','uuid','campaign_status'], 'generic campaign transition RPC still exists');
select is_definer('public', 'transition_campaign_status', array['uuid','uuid','campaign_status'], 'generic campaign transition RPC remains SECURITY DEFINER');
select is((select pg_catalog.pg_get_userbyid(proowner) from pg_catalog.pg_proc where oid='public.transition_campaign_status(uuid,uuid,public.campaign_status)'::regprocedure), 'postgres', 'generic campaign transition RPC owner remains postgres');
select is((select proconfig from pg_catalog.pg_proc where oid='public.transition_campaign_status(uuid,uuid,public.campaign_status)'::regprocedure), array['search_path=""']::text[], 'generic campaign transition RPC keeps an empty search path');
select is((select count(*)::integer from pg_catalog.pg_proc where pronamespace='public'::regnamespace and proname='transition_campaign_status'), 1, 'generic campaign transition RPC overload count is unchanged');
select is(pg_catalog.pg_get_function_identity_arguments('public.transition_campaign_status(uuid,uuid,public.campaign_status)'::regprocedure), 'org_id uuid, campaign_id uuid, new_status campaign_status', 'generic transition arguments are unchanged');
select is(pg_catalog.pg_get_function_result('public.transition_campaign_status(uuid,uuid,public.campaign_status)'::regprocedure), 'TABLE(authoritative_campaign_id uuid, status campaign_status)', 'generic transition result is unchanged');
select function_privs_are('public', 'transition_campaign_status', array['uuid','uuid','campaign_status'], 'authenticated', array['EXECUTE'], 'authenticated may still execute generic campaign transition RPC');
select function_privs_are('public', 'transition_campaign_status', array['uuid','uuid','campaign_status'], 'anon', array[]::text[], 'anon cannot execute generic campaign transition RPC');
select function_privs_are('public', 'transition_campaign_status', array['uuid','uuid','campaign_status'], 'service_role', array[]::text[], 'service role cannot execute generic campaign transition RPC');
select ok(not pg_catalog.has_function_privilege('public', 'public.transition_campaign_status(uuid,uuid,public.campaign_status)', 'EXECUTE'), 'PUBLIC cannot execute generic campaign transition RPC');
select ok(position('CAMPAIGN_PRODUCTION_RELEASE_RPC_REQUIRED' in pg_catalog.pg_get_functiondef('public.transition_campaign_status(uuid,uuid,public.campaign_status)'::regprocedure)) > 0, 'generic campaign transition RPC explicitly rejects the protected edge');
select policies_are('storage', 'objects', array['artwork_asset_intakes_exact_insert'], 'D3B1 preserves the Storage policy inventory');

-- Privileged rolled-back fixtures; no application insertion path is created.
insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
select
  ('d3b10000-0000-0000-0000-' || lpad(user_no::text,12,'0'))::uuid,
  'd3b1-user-' || user_no || '@example.com',
  'x',
  '{}'::jsonb,
  pg_catalog.now(),
  pg_catalog.now()
from generate_series(1,6) as user_no;

insert into public.organizations(id,name,status) values
  ('d3b11000-0000-0000-0000-000000000001','D3B1 Primary','active'),
  ('d3b11000-0000-0000-0000-000000000002','D3B1 Foreign','active');

insert into public.organization_memberships(id,organization_id,user_id,role,status) values
  ('d3b12000-0000-0000-0000-000000000001','d3b11000-0000-0000-0000-000000000001','d3b10000-0000-0000-0000-000000000001','owner','active'),
  ('d3b12000-0000-0000-0000-000000000002','d3b11000-0000-0000-0000-000000000001','d3b10000-0000-0000-0000-000000000002','administrator','active'),
  ('d3b12000-0000-0000-0000-000000000003','d3b11000-0000-0000-0000-000000000001','d3b10000-0000-0000-0000-000000000003','sales_manager','active'),
  ('d3b12000-0000-0000-0000-000000000004','d3b11000-0000-0000-0000-000000000001','d3b10000-0000-0000-0000-000000000004','designer','active'),
  ('d3b12000-0000-0000-0000-000000000005','d3b11000-0000-0000-0000-000000000001','d3b10000-0000-0000-0000-000000000005','salesperson','active'),
  ('d3b12000-0000-0000-0000-000000000006','d3b11000-0000-0000-0000-000000000002','d3b10000-0000-0000-0000-000000000006','owner','active');

insert into public.profiles(id,normalized_email,active_organization_id,status)
select
  ('d3b10000-0000-0000-0000-' || lpad(user_no::text,12,'0'))::uuid,
  'd3b1-user-' || user_no || '@example.com',
  case
    when user_no = 6 then 'd3b11000-0000-0000-0000-000000000002'::uuid
    else 'd3b11000-0000-0000-0000-000000000001'::uuid
  end,
  'active'::public.record_status
from generate_series(1,6) as user_no
on conflict(id) do update set
  active_organization_id = excluded.active_organization_id,
  status = excluded.status;

insert into public.campaigns(
  id,
  organization_id,
  name,
  territory,
  product_type,
  currency,
  publication_date,
  sales_deadline,
  artwork_deadline,
  proof_deadline,
  print_deadline,
  mailing_quantity,
  estimated_printing_cost_cents,
  estimated_postage_cost_cents,
  configured_slot_count,
  standard_slot_price_cents,
  category_exclusivity_enabled,
  status
)
select
  ('d3b15000-0000-0000-0000-' || lpad(campaign_no::text,12,'0'))::uuid,
  organization_id,
  'D3B1 Campaign ' || campaign_no,
  'D3B1 Territory',
  'Postcard',
  'USD',
  date '2028-12-31',
  date '2028-12-01',
  date '2028-12-05',
  date '2028-12-10',
  date '2028-12-15',
  1000,
  10000,
  5000,
  1,
  25000,
  false,
  campaign_status
from (values
  (1,'d3b11000-0000-0000-0000-000000000001'::uuid,'proofing'::public.campaign_status),
  (2,'d3b11000-0000-0000-0000-000000000001','proofing'),
  (3,'d3b11000-0000-0000-0000-000000000001','proofing'),
  (4,'d3b11000-0000-0000-0000-000000000002','proofing'),
  (5,'d3b11000-0000-0000-0000-000000000001','proofing'),
  (6,'d3b11000-0000-0000-0000-000000000002','proofing'),
  (7,'d3b11000-0000-0000-0000-000000000001','proofing'),
  (8,'d3b11000-0000-0000-0000-000000000001','proofing'),
  (9,'d3b11000-0000-0000-0000-000000000001','proofing'),
  (10,'d3b11000-0000-0000-0000-000000000001','proofing'),
  (11,'d3b11000-0000-0000-0000-000000000001','proofing'),
  (12,'d3b11000-0000-0000-0000-000000000001','selling'),
  (13,'d3b11000-0000-0000-0000-000000000001','selling'),
  (14,'d3b11000-0000-0000-0000-000000000001','artwork_collection'),
  (15,'d3b11000-0000-0000-0000-000000000001','ready_for_print'),
  (16,'d3b11000-0000-0000-0000-000000000001','sent_to_printer'),
  (17,'d3b11000-0000-0000-0000-000000000001','mailed_or_published'),
  (18,'d3b11000-0000-0000-0000-000000000001','proofing'),
  (19,'d3b11000-0000-0000-0000-000000000001','proofing'),
  (20,'d3b11000-0000-0000-0000-000000000001','proofing'),
  (21,'d3b11000-0000-0000-0000-000000000001','proofing'),
  (22,'d3b11000-0000-0000-0000-000000000001','proofing'),
  (23,'d3b11000-0000-0000-0000-000000000001','draft'),
  (24,'d3b11000-0000-0000-0000-000000000001','draft'),
  (25,'d3b11000-0000-0000-0000-000000000001','selling'),
  (26,'d3b11000-0000-0000-0000-000000000001','selling'),
  (27,'d3b11000-0000-0000-0000-000000000001','selling'),
  (28,'d3b11000-0000-0000-0000-000000000001','artwork_collection'),
  (29,'d3b11000-0000-0000-0000-000000000001','artwork_collection'),
  (30,'d3b11000-0000-0000-0000-000000000001','artwork_collection'),
  (31,'d3b11000-0000-0000-0000-000000000001','ready_for_print'),
  (32,'d3b11000-0000-0000-0000-000000000001','ready_for_print'),
  (33,'d3b11000-0000-0000-0000-000000000001','ready_for_print'),
  (34,'d3b11000-0000-0000-0000-000000000001','sent_to_printer'),
  (35,'d3b11000-0000-0000-0000-000000000001','sent_to_printer'),
  (36,'d3b11000-0000-0000-0000-000000000001','mailed_or_published'),
  (37,'d3b11000-0000-0000-0000-000000000001','mailed_or_published'),
  (38,'d3b11000-0000-0000-0000-000000000001','draft')
) as fixture(campaign_no, organization_id, campaign_status);

-- Evidence integrity, tenant identity, replay identity, and immutability.
select lives_ok($$
  insert into public.campaign_production_releases(
    organization_id,
    campaign_id,
    operation_id,
    source_status,
    target_status,
    releasing_membership_id
  ) values (
    'd3b11000-0000-0000-0000-000000000001',
    'd3b15000-0000-0000-0000-000000000001',
    'd3b1f000-0000-0000-0000-000000000001',
    'proofing',
    'ready_for_print',
    'd3b12000-0000-0000-0000-000000000001'
  )
$$, 'privileged test fixture can insert valid internal release evidence');
select ok((select id is not null from public.campaign_production_releases where campaign_id='d3b15000-0000-0000-0000-000000000001'), 'release id is database generated');
select ok((select released_at=pg_catalog.transaction_timestamp() from public.campaign_production_releases where campaign_id='d3b15000-0000-0000-0000-000000000001'), 'released timestamp is database-generated transaction time');
select throws_ok($$insert into public.campaign_production_releases(organization_id,campaign_id,operation_id,source_status,target_status,releasing_membership_id) values('d3b11000-0000-0000-0000-000000000001','d3b15000-0000-0000-0000-000000000002','d3b1f000-0000-0000-0000-000000000002','selling','ready_for_print','d3b12000-0000-0000-0000-000000000001')$$, '23514', null, 'release source status must be proofing');
select throws_ok($$insert into public.campaign_production_releases(organization_id,campaign_id,operation_id,source_status,target_status,releasing_membership_id) values('d3b11000-0000-0000-0000-000000000001','d3b15000-0000-0000-0000-000000000003','d3b1f000-0000-0000-0000-000000000003','proofing','sent_to_printer','d3b12000-0000-0000-0000-000000000001')$$, '23514', null, 'release target status must be ready for print');
select throws_ok($$insert into public.campaign_production_releases(organization_id,campaign_id,operation_id,source_status,target_status,releasing_membership_id) values('d3b11000-0000-0000-0000-000000000001','d3b15000-0000-0000-0000-000000000004','d3b1f000-0000-0000-0000-000000000004','proofing','ready_for_print','d3b12000-0000-0000-0000-000000000001')$$, '23503', null, 'organization and campaign mismatch is rejected');
select throws_ok($$insert into public.campaign_production_releases(organization_id,campaign_id,operation_id,source_status,target_status,releasing_membership_id) values('d3b11000-0000-0000-0000-000000000001','d3b15000-0000-0000-0000-000000000002','d3b1f000-0000-0000-0000-000000000005','proofing','ready_for_print','d3b12000-0000-0000-0000-000000000006')$$, '23503', null, 'organization and releasing membership mismatch is rejected');
select throws_ok($$insert into public.campaign_production_releases(organization_id,campaign_id,operation_id,source_status,target_status,releasing_membership_id) values('d3b11000-0000-0000-0000-000000000001','d3b15000-0000-0000-0000-000000000001','d3b1f000-0000-0000-0000-000000000006','proofing','ready_for_print','d3b12000-0000-0000-0000-000000000001')$$, '23505', null, 'a campaign can have only one production release');
select throws_ok($$insert into public.campaign_production_releases(organization_id,campaign_id,operation_id,source_status,target_status,releasing_membership_id) values('d3b11000-0000-0000-0000-000000000001','d3b15000-0000-0000-0000-000000000005','d3b1f000-0000-0000-0000-000000000001','proofing','ready_for_print','d3b12000-0000-0000-0000-000000000001')$$, '23505', null, 'an operation id is unique within an organization');
select lives_ok($$insert into public.campaign_production_releases(organization_id,campaign_id,operation_id,source_status,target_status,releasing_membership_id) values('d3b11000-0000-0000-0000-000000000002','d3b15000-0000-0000-0000-000000000006','d3b1f000-0000-0000-0000-000000000001','proofing','ready_for_print','d3b12000-0000-0000-0000-000000000006')$$, 'the same operation id is valid in another organization');
select throws_ok($$update public.campaign_production_releases set released_at=pg_catalog.now() where campaign_id='d3b15000-0000-0000-0000-000000000001'$$, '55000', 'CAMPAIGN_PRODUCTION_RELEASE_IMMUTABLE', 'release UPDATE is rejected even for postgres');
select throws_ok($$delete from public.campaign_production_releases where campaign_id='d3b15000-0000-0000-0000-000000000001'$$, '55000', 'CAMPAIGN_PRODUCTION_RELEASE_IMMUTABLE', 'release DELETE is rejected even for postgres');
select is((select count(*) from public.audit_events), 0::bigint, 'fixture evidence insertion creates no audit event');

-- Campaign transition guard behavior.
select throws_ok($$update public.campaigns set status='ready_for_print' where id='d3b15000-0000-0000-0000-000000000007'$$, '55000', 'CAMPAIGN_PRODUCTION_RELEASE_REQUIRED', 'direct protected transition without evidence is rejected');
select is((select status from public.campaigns where id='d3b15000-0000-0000-0000-000000000007'), 'proofing'::public.campaign_status, 'trigger rejection leaves campaign status unchanged');
select is((select count(*) from public.audit_events where entity_id='d3b15000-0000-0000-0000-000000000007'), 0::bigint, 'trigger rejection creates no audit event');
insert into public.campaign_production_releases(organization_id,campaign_id,operation_id,source_status,target_status,releasing_membership_id) values('d3b11000-0000-0000-0000-000000000001','d3b15000-0000-0000-0000-000000000008','d3b1f000-0000-0000-0000-000000000008','proofing','ready_for_print','d3b12000-0000-0000-0000-000000000001');
select lives_ok($$update public.campaigns set status='ready_for_print' where id='d3b15000-0000-0000-0000-000000000008'$$, 'matching release evidence allows the protected transition');
insert into public.campaign_production_releases(organization_id,campaign_id,operation_id,source_status,target_status,releasing_membership_id) values('d3b11000-0000-0000-0000-000000000001','d3b15000-0000-0000-0000-000000000009','d3b1f000-0000-0000-0000-000000000009','proofing','ready_for_print','d3b12000-0000-0000-0000-000000000001');
select throws_ok($$update public.campaigns set status='ready_for_print' where id='d3b15000-0000-0000-0000-000000000010'$$, '55000', 'CAMPAIGN_PRODUCTION_RELEASE_REQUIRED', 'evidence for another campaign cannot authorize transition');
select throws_ok($$update public.campaigns set status='ready_for_print' where id='d3b15000-0000-0000-0000-000000000011'$$, '55000', 'CAMPAIGN_PRODUCTION_RELEASE_REQUIRED', 'evidence from another organization cannot authorize transition');
select lives_ok($$update public.campaigns set name='D3B1 Metadata Updated' where id='d3b15000-0000-0000-0000-000000000012'$$, 'unrelated campaign metadata updates remain allowed');
select lives_ok($$update public.campaigns set status='artwork_collection' where id='d3b15000-0000-0000-0000-000000000013'$$, 'selling to artwork collection remains allowed by the guard');
select lives_ok($$update public.campaigns set status='proofing' where id='d3b15000-0000-0000-0000-000000000014'$$, 'artwork collection to proofing remains allowed by the guard');
select throws_ok($$update public.campaigns set status='sent_to_printer' where id='d3b15000-0000-0000-0000-000000000015'$$, '55000', 'CAMPAIGN_PRINTER_SUBMISSION_REQUIRED', 'ready for print to sent to printer now requires printer evidence');
select throws_ok($$update public.campaigns set status='mailed_or_published' where id='d3b15000-0000-0000-0000-000000000016'$$, '55000', 'CAMPAIGN_FULFILLMENT_EVIDENCE_REQUIRED', 'sent to printer requires fulfillment evidence');
select throws_ok($$update public.campaigns set status='completed' where id='d3b15000-0000-0000-0000-000000000017'$$, '55000', 'CAMPAIGN_CLOSEOUT_COMPLETION_REQUIRED', 'completion requires closeout evidence');

set local role authenticated;
select throws_ok($$update public.campaigns set status='ready_for_print' where id='d3b15000-0000-0000-0000-000000000018'$$, '42501', null, 'authenticated direct campaign update remains denied independently');
reset role;

-- A temporarily privileged ordinary role receives the stable guard token even
-- though the internal evidence table remains unreadable to that role.
grant select, update on public.campaigns to service_role;
set local role service_role;
select throws_ok($$select * from public.campaign_production_releases$$, '42501', null, 'privileged ordinary caller still cannot read release evidence');
select throws_ok($$update public.campaigns set status='ready_for_print' where id='d3b15000-0000-0000-0000-000000000019'$$, '55000', 'CAMPAIGN_PRODUCTION_RELEASE_REQUIRED', 'guard fails closed with a safe token for a privileged ordinary caller');
reset role;
revoke select, update on public.campaigns from service_role;

-- Generic transition protected-edge behavior for every previously authorized
-- role: no status change, release evidence, or audit event.
set local role authenticated;
select throws_ok($$with claim as (select set_config('request.jwt.claim.sub','d3b10000-0000-0000-0000-000000000001',true)) select * from public.transition_campaign_status((select 'd3b11000-0000-0000-0000-000000000001'::uuid from claim),'d3b15000-0000-0000-0000-000000000020','ready_for_print')$$, '55000', 'CAMPAIGN_PRODUCTION_RELEASE_RPC_REQUIRED', 'Owner cannot use generic RPC for production release');
select throws_ok($$with claim as (select set_config('request.jwt.claim.sub','d3b10000-0000-0000-0000-000000000002',true)) select * from public.transition_campaign_status((select 'd3b11000-0000-0000-0000-000000000001'::uuid from claim),'d3b15000-0000-0000-0000-000000000021','ready_for_print')$$, '55000', 'CAMPAIGN_PRODUCTION_RELEASE_RPC_REQUIRED', 'Administrator cannot use generic RPC for production release');
select throws_ok($$with claim as (select set_config('request.jwt.claim.sub','d3b10000-0000-0000-0000-000000000004',true)) select * from public.transition_campaign_status((select 'd3b11000-0000-0000-0000-000000000001'::uuid from claim),'d3b15000-0000-0000-0000-000000000022','ready_for_print')$$, '55000', 'CAMPAIGN_PRODUCTION_RELEASE_RPC_REQUIRED', 'Designer cannot use generic RPC for production release');
reset role;
select is((select count(*) from public.campaigns where id in ('d3b15000-0000-0000-0000-000000000020','d3b15000-0000-0000-0000-000000000021','d3b15000-0000-0000-0000-000000000022') and status='proofing'), 3::bigint, 'rejected generic releases leave all campaign statuses unchanged');
select is((select count(*) from public.campaign_production_releases where campaign_id in ('d3b15000-0000-0000-0000-000000000020','d3b15000-0000-0000-0000-000000000021','d3b15000-0000-0000-0000-000000000022')), 0::bigint, 'rejected generic releases create no release evidence');
select is((select count(*) from public.audit_events where entity_id in ('d3b15000-0000-0000-0000-000000000020','d3b15000-0000-0000-0000-000000000021','d3b15000-0000-0000-0000-000000000022')), 0::bigint, 'rejected generic releases create no audit events');

-- All unrelated accepted transitions retain their established authorized role
-- matrix in the generic RPC.
set local role authenticated;
select lives_ok($$with claim as (select set_config('request.jwt.claim.sub','d3b10000-0000-0000-0000-000000000001',true)) select * from public.transition_campaign_status((select 'd3b11000-0000-0000-0000-000000000001'::uuid from claim),'d3b15000-0000-0000-0000-000000000023','selling')$$, 'Owner retains draft to selling');
select lives_ok($$with claim as (select set_config('request.jwt.claim.sub','d3b10000-0000-0000-0000-000000000002',true)) select * from public.transition_campaign_status((select 'd3b11000-0000-0000-0000-000000000001'::uuid from claim),'d3b15000-0000-0000-0000-000000000024','selling')$$, 'Administrator retains draft to selling');
select lives_ok($$with claim as (select set_config('request.jwt.claim.sub','d3b10000-0000-0000-0000-000000000003',true)) select * from public.transition_campaign_status((select 'd3b11000-0000-0000-0000-000000000001'::uuid from claim),'d3b15000-0000-0000-0000-000000000038','selling')$$, 'Sales Manager retains draft to selling');
select lives_ok($$with claim as (select set_config('request.jwt.claim.sub','d3b10000-0000-0000-0000-000000000001',true)) select * from public.transition_campaign_status((select 'd3b11000-0000-0000-0000-000000000001'::uuid from claim),'d3b15000-0000-0000-0000-000000000025','artwork_collection')$$, 'Owner retains selling to artwork collection');
select lives_ok($$with claim as (select set_config('request.jwt.claim.sub','d3b10000-0000-0000-0000-000000000002',true)) select * from public.transition_campaign_status((select 'd3b11000-0000-0000-0000-000000000001'::uuid from claim),'d3b15000-0000-0000-0000-000000000026','artwork_collection')$$, 'Administrator retains selling to artwork collection');
select lives_ok($$with claim as (select set_config('request.jwt.claim.sub','d3b10000-0000-0000-0000-000000000003',true)) select * from public.transition_campaign_status((select 'd3b11000-0000-0000-0000-000000000001'::uuid from claim),'d3b15000-0000-0000-0000-000000000027','artwork_collection')$$, 'Sales Manager retains selling to artwork collection');
select lives_ok($$with claim as (select set_config('request.jwt.claim.sub','d3b10000-0000-0000-0000-000000000001',true)) select * from public.transition_campaign_status((select 'd3b11000-0000-0000-0000-000000000001'::uuid from claim),'d3b15000-0000-0000-0000-000000000028','proofing')$$, 'Owner retains artwork collection to proofing');
select lives_ok($$with claim as (select set_config('request.jwt.claim.sub','d3b10000-0000-0000-0000-000000000002',true)) select * from public.transition_campaign_status((select 'd3b11000-0000-0000-0000-000000000001'::uuid from claim),'d3b15000-0000-0000-0000-000000000029','proofing')$$, 'Administrator retains artwork collection to proofing');
select lives_ok($$with claim as (select set_config('request.jwt.claim.sub','d3b10000-0000-0000-0000-000000000003',true)) select * from public.transition_campaign_status((select 'd3b11000-0000-0000-0000-000000000001'::uuid from claim),'d3b15000-0000-0000-0000-000000000030','proofing')$$, 'Sales Manager retains artwork collection to proofing');
select throws_ok($$with claim as (select set_config('request.jwt.claim.sub','d3b10000-0000-0000-0000-000000000001',true)) select * from public.transition_campaign_status((select 'd3b11000-0000-0000-0000-000000000001'::uuid from claim),'d3b15000-0000-0000-0000-000000000031','sent_to_printer')$$, '55000', 'CAMPAIGN_PRINTER_SUBMISSION_RPC_REQUIRED', 'Owner cannot use generic RPC for printer submission');
select throws_ok($$with claim as (select set_config('request.jwt.claim.sub','d3b10000-0000-0000-0000-000000000002',true)) select * from public.transition_campaign_status((select 'd3b11000-0000-0000-0000-000000000001'::uuid from claim),'d3b15000-0000-0000-0000-000000000032','sent_to_printer')$$, '55000', 'CAMPAIGN_PRINTER_SUBMISSION_RPC_REQUIRED', 'Administrator cannot use generic RPC for printer submission');
select throws_ok($$with claim as (select set_config('request.jwt.claim.sub','d3b10000-0000-0000-0000-000000000004',true)) select * from public.transition_campaign_status((select 'd3b11000-0000-0000-0000-000000000001'::uuid from claim),'d3b15000-0000-0000-0000-000000000033','sent_to_printer')$$, '55000', 'CAMPAIGN_PRINTER_SUBMISSION_RPC_REQUIRED', 'Designer cannot use generic RPC for printer submission');
select throws_ok($$with claim as (select set_config('request.jwt.claim.sub','d3b10000-0000-0000-0000-000000000001',true)) select * from public.transition_campaign_status((select 'd3b11000-0000-0000-0000-000000000001'::uuid from claim),'d3b15000-0000-0000-0000-000000000034','mailed_or_published')$$, '55000', 'CAMPAIGN_FULFILLMENT_RPC_REQUIRED', 'Owner must use fulfillment RPC');
select throws_ok($$with claim as (select set_config('request.jwt.claim.sub','d3b10000-0000-0000-0000-000000000002',true)) select * from public.transition_campaign_status((select 'd3b11000-0000-0000-0000-000000000001'::uuid from claim),'d3b15000-0000-0000-0000-000000000035','mailed_or_published')$$, '55000', 'CAMPAIGN_FULFILLMENT_RPC_REQUIRED', 'Administrator must use fulfillment RPC');
select throws_ok($$with claim as (select set_config('request.jwt.claim.sub','d3b10000-0000-0000-0000-000000000001',true)) select * from public.transition_campaign_status((select 'd3b11000-0000-0000-0000-000000000001'::uuid from claim),'d3b15000-0000-0000-0000-000000000036','completed')$$, '55000', 'CAMPAIGN_CLOSEOUT_RPC_REQUIRED', 'Owner must use closeout RPC');
select throws_ok($$with claim as (select set_config('request.jwt.claim.sub','d3b10000-0000-0000-0000-000000000002',true)) select * from public.transition_campaign_status((select 'd3b11000-0000-0000-0000-000000000001'::uuid from claim),'d3b15000-0000-0000-0000-000000000037','completed')$$, '55000', 'CAMPAIGN_CLOSEOUT_RPC_REQUIRED', 'Administrator must use closeout RPC');
reset role;
select is((select count(*) from public.audit_events where event_type='campaign.status_changed' and entity_id in ('d3b15000-0000-0000-0000-000000000023','d3b15000-0000-0000-0000-000000000024','d3b15000-0000-0000-0000-000000000025','d3b15000-0000-0000-0000-000000000026','d3b15000-0000-0000-0000-000000000027','d3b15000-0000-0000-0000-000000000028','d3b15000-0000-0000-0000-000000000029','d3b15000-0000-0000-0000-000000000030','d3b15000-0000-0000-0000-000000000031','d3b15000-0000-0000-0000-000000000032','d3b15000-0000-0000-0000-000000000033','d3b15000-0000-0000-0000-000000000034','d3b15000-0000-0000-0000-000000000035','d3b15000-0000-0000-0000-000000000036','d3b15000-0000-0000-0000-000000000037','d3b15000-0000-0000-0000-000000000038')), 9::bigint, 'unprotected generic transitions retain one status-change audit');
select is((select count(*) from public.audit_events where event_type='campaign.production_released'), 0::bigint, 'D3B1 creates no production-release audit event');

select * from finish();
rollback;

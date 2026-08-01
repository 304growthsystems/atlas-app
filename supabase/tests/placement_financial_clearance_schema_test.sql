begin;
create extension if not exists pgtap;
select no_plan();

-- Catalog contract.
select has_table('public', 'placement_payment_requirements', 'requirements table exists');
select has_table('public', 'payment_receipts', 'receipts table exists');
select has_table('public', 'payment_receipt_clearances', 'receipt clearances table exists');
select has_table('public', 'payment_allocations', 'allocations table exists');
select has_table('public', 'payment_allocation_reversals', 'allocation reversals table exists');
select has_table('public', 'placement_payment_waivers', 'waivers table exists');

select columns_are(
  'public',
  'placement_payment_requirements',
  array[
    'id',
    'organization_id',
    'placement_id',
    'advertiser_id',
    'campaign_id',
    'required_amount_cents',
    'currency',
    'requirement_basis',
    'created_by_membership_id',
    'created_at'
  ],
  'requirement columns are exact'
);
select columns_are(
  'public',
  'payment_receipts',
  array[
    'id',
    'organization_id',
    'advertiser_id',
    'gross_amount_cents',
    'currency',
    'received_at',
    'payment_method',
    'reference',
    'recorded_by_membership_id',
    'created_at',
    'operation_id'
  ],
  'receipt columns are exact'
);
select columns_are(
  'public',
  'payment_receipt_clearances',
  array[
    'id',
    'organization_id',
    'receipt_id',
    'cleared_by_membership_id',
    'cleared_at',
    'clearance_reference',
    'created_at'
  ],
  'clearance columns are exact'
);
select columns_are(
  'public',
  'payment_allocations',
  array[
    'id',
    'organization_id',
    'receipt_id',
    'payment_requirement_id',
    'placement_id',
    'advertiser_id',
    'allocated_amount_cents',
    'allocated_by_membership_id',
    'created_at',
    'operation_id'
  ],
  'allocation columns are exact'
);
select columns_are(
  'public',
  'payment_allocation_reversals',
  array[
    'id',
    'organization_id',
    'payment_allocation_id',
    'reversal_type',
    'reversal_amount_cents',
    'reason',
    'recorded_by_membership_id',
    'effective_at',
    'created_at',
    'operation_id'
  ],
  'reversal columns are exact'
);
select columns_are(
  'public',
  'placement_payment_waivers',
  array[
    'id',
    'organization_id',
    'payment_requirement_id',
    'placement_id',
    'advertiser_id',
    'waiving_membership_id',
    'reason',
    'created_at',
    'operation_id'
  ],
  'waiver columns are exact'
);

select col_type_is('public', 'placement_payment_requirements', 'required_amount_cents', 'bigint', 'requirement amount type');
select col_type_is('public', 'payment_receipts', 'gross_amount_cents', 'bigint', 'receipt amount type');
select col_type_is('public', 'payment_allocations', 'allocated_amount_cents', 'bigint', 'allocation amount type');
select col_type_is('public', 'payment_allocation_reversals', 'reversal_amount_cents', 'bigint', 'reversal amount type');
select col_not_null('public', 'placement_payment_requirements', 'requirement_basis', 'requirement basis is required');
select col_not_null('public', 'payment_receipt_clearances', 'cleared_at', 'clearance timestamp is required');

select ok(
  exists (
    select 1
    from pg_catalog.pg_constraint as c
    where c.conrelid = 'public.placement_payment_requirements'::regclass
      and c.conname = 'placement_payment_requirements_placement_key'
      and c.contype = 'u'
  ),
  'one requirement per placement is enforced'
);
select ok(
  exists (
    select 1
    from pg_catalog.pg_constraint as c
    where c.conrelid = 'public.payment_receipts'::regclass
      and c.conname = 'payment_receipts_org_identity_key'
      and c.contype = 'u'
  ),
  'receipt organization and advertiser identity is uniquely addressable'
);
select ok(
  exists (
    select 1
    from pg_catalog.pg_constraint as c
    where c.conrelid = 'public.payment_receipt_clearances'::regclass
      and c.conname = 'payment_receipt_clearances_receipt_key'
      and c.contype = 'u'
  ),
  'one clearance per receipt is enforced'
);
select ok(
  exists (
    select 1
    from pg_catalog.pg_constraint as c
    where c.conrelid = 'public.placement_payment_waivers'::regclass
      and c.conname = 'placement_payment_waivers_requirement_key'
      and c.contype = 'u'
  ),
  'one waiver per requirement is enforced'
);

select has_index('public', 'payment_allocations', 'payment_allocations_receipt_idx', 'receipt allocation index exists');
select has_index('public', 'payment_allocations', 'payment_allocations_requirement_idx', 'requirement allocation index exists');
select has_index('public', 'payment_allocation_reversals', 'payment_allocation_reversals_allocation_idx', 'allocation reversal index exists');

select trigger_is('public', 'placement_payment_requirements', 'placement_payment_requirements_reject_mutation', 'public', 'reject_financial_evidence_mutation', 'requirement immutability trigger exists');
select trigger_is('public', 'payment_receipts', 'payment_receipts_reject_mutation', 'public', 'reject_financial_evidence_mutation', 'receipt immutability trigger exists');
select trigger_is('public', 'payment_receipt_clearances', 'payment_receipt_clearances_reject_mutation', 'public', 'reject_financial_evidence_mutation', 'clearance immutability trigger exists');
select trigger_is('public', 'payment_allocations', 'payment_allocations_reject_mutation', 'public', 'reject_financial_evidence_mutation', 'allocation immutability trigger exists');
select trigger_is('public', 'payment_allocation_reversals', 'payment_allocation_reversals_reject_mutation', 'public', 'reject_financial_evidence_mutation', 'reversal immutability trigger exists');
select trigger_is('public', 'placement_payment_waivers', 'placement_payment_waivers_reject_mutation', 'public', 'reject_financial_evidence_mutation', 'waiver immutability trigger exists');

select ok((select relrowsecurity from pg_catalog.pg_class where oid = 'public.placement_payment_requirements'::regclass), 'requirements RLS enabled');
select ok((select relrowsecurity from pg_catalog.pg_class where oid = 'public.payment_receipts'::regclass), 'receipts RLS enabled');
select ok((select relrowsecurity from pg_catalog.pg_class where oid = 'public.payment_receipt_clearances'::regclass), 'clearances RLS enabled');
select ok((select relrowsecurity from pg_catalog.pg_class where oid = 'public.payment_allocations'::regclass), 'allocations RLS enabled');
select ok((select relrowsecurity from pg_catalog.pg_class where oid = 'public.payment_allocation_reversals'::regclass), 'reversals RLS enabled');
select ok((select relrowsecurity from pg_catalog.pg_class where oid = 'public.placement_payment_waivers'::regclass), 'waivers RLS enabled');

select policies_are('public', 'placement_payment_requirements', array[]::text[], 'no direct requirement row policies');
select policies_are('public', 'payment_receipts', array[]::text[], 'no direct receipt row policies');
select policies_are('public', 'payment_receipt_clearances', array[]::text[], 'no direct clearance row policies');
select policies_are('public', 'payment_allocations', array[]::text[], 'no direct allocation row policies');
select policies_are('public', 'payment_allocation_reversals', array[]::text[], 'no direct reversal row policies');
select policies_are('public', 'placement_payment_waivers', array[]::text[], 'no direct waiver row policies');

select table_privs_are('public', 'placement_payment_requirements', 'anon', array[]::text[], 'anon has no requirement table privileges');
select table_privs_are('public', 'placement_payment_requirements', 'authenticated', array[]::text[], 'authenticated has no requirement table privileges');
select table_privs_are('public', 'placement_payment_requirements', 'service_role', array[]::text[], 'service role has no direct requirement table privileges');
select table_privs_are('public', 'payment_receipts', 'anon', array[]::text[], 'anon has no receipt table privileges');
select table_privs_are('public', 'payment_receipts', 'authenticated', array[]::text[], 'authenticated has no receipt table privileges');
select table_privs_are('public', 'payment_receipts', 'service_role', array[]::text[], 'service role has no direct receipt table privileges');
select table_privs_are('public', 'payment_receipt_clearances', 'anon', array[]::text[], 'anon has no clearance table privileges');
select table_privs_are('public', 'payment_receipt_clearances', 'authenticated', array[]::text[], 'authenticated has no clearance table privileges');
select table_privs_are('public', 'payment_receipt_clearances', 'service_role', array[]::text[], 'service role has no direct clearance table privileges');
select table_privs_are('public', 'payment_allocations', 'anon', array[]::text[], 'anon has no allocation table privileges');
select table_privs_are('public', 'payment_allocations', 'authenticated', array[]::text[], 'authenticated has no allocation table privileges');
select table_privs_are('public', 'payment_allocations', 'service_role', array[]::text[], 'service role has no direct allocation table privileges');
select table_privs_are('public', 'payment_allocation_reversals', 'anon', array[]::text[], 'anon has no reversal table privileges');
select table_privs_are('public', 'payment_allocation_reversals', 'authenticated', array[]::text[], 'authenticated has no reversal table privileges');
select table_privs_are('public', 'payment_allocation_reversals', 'service_role', array[]::text[], 'service role has no direct reversal table privileges');
select table_privs_are('public', 'placement_payment_waivers', 'anon', array[]::text[], 'anon has no waiver table privileges');
select table_privs_are('public', 'placement_payment_waivers', 'authenticated', array[]::text[], 'authenticated has no waiver table privileges');
select table_privs_are('public', 'placement_payment_waivers', 'service_role', array[]::text[], 'service role has no direct waiver table privileges');

select has_function('public', 'calculate_placement_financial_clearance', array['uuid', 'uuid'], 'internal clearance function exists');
select is_definer('public', 'calculate_placement_financial_clearance', array['uuid', 'uuid'], 'clearance function is security definer');
select is(
  (
    select proconfig
    from pg_catalog.pg_proc
    where oid = 'public.calculate_placement_financial_clearance(uuid,uuid)'::regprocedure
  ),
  array['search_path=""']::text[],
  'clearance function has empty search path'
);
select function_privs_are('public', 'calculate_placement_financial_clearance', array['uuid', 'uuid'], 'anon', array[]::text[], 'anon cannot execute clearance function');
select function_privs_are('public', 'calculate_placement_financial_clearance', array['uuid', 'uuid'], 'authenticated', array[]::text[], 'authenticated cannot execute clearance function');
select ok(not has_function_privilege('public', 'public.calculate_placement_financial_clearance(uuid,uuid)', 'EXECUTE'), 'PUBLIC cannot execute clearance function');

select policies_are('storage', 'objects', array['artwork_asset_intakes_exact_insert'], 'D2A1 does not change Storage policies');

-- Fixture graph.
insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at) values
  ('d2a10000-0000-0000-0000-000000000001','owner@d2a1.test','x','{}',now(),now()),
  ('d2a10000-0000-0000-0000-000000000002','finance@d2a1.test','x','{}',now(),now()),
  ('d2a10000-0000-0000-0000-000000000003','other@d2a1.test','x','{}',now(),now());

insert into public.organizations(id,name) values
  ('d2a11000-0000-0000-0000-000000000001','D2A1 Org A'),
  ('d2a11000-0000-0000-0000-000000000002','D2A1 Org B');

insert into public.organization_memberships(id,organization_id,user_id,role,status) values
  ('d2a12000-0000-0000-0000-000000000001','d2a11000-0000-0000-0000-000000000001','d2a10000-0000-0000-0000-000000000001','owner','active'),
  ('d2a12000-0000-0000-0000-000000000002','d2a11000-0000-0000-0000-000000000001','d2a10000-0000-0000-0000-000000000002','finance','active'),
  ('d2a12000-0000-0000-0000-000000000003','d2a11000-0000-0000-0000-000000000001','d2a10000-0000-0000-0000-000000000003','salesperson','archived'),
  ('d2a12000-0000-0000-0000-000000000004','d2a11000-0000-0000-0000-000000000002','d2a10000-0000-0000-0000-000000000003','owner','active');

insert into public.profiles(id,normalized_email,active_organization_id) values
  ('d2a10000-0000-0000-0000-000000000001','owner@d2a1.test','d2a11000-0000-0000-0000-000000000001'),
  ('d2a10000-0000-0000-0000-000000000002','finance@d2a1.test','d2a11000-0000-0000-0000-000000000001'),
  ('d2a10000-0000-0000-0000-000000000003','other@d2a1.test','d2a11000-0000-0000-0000-000000000001');

insert into public.advertisers(id,organization_id,name,normalized_name,category) values
  ('d2a14000-0000-0000-0000-000000000001','d2a11000-0000-0000-0000-000000000001','Alpha Dental','alpha dental','Dental'),
  ('d2a14000-0000-0000-0000-000000000002','d2a11000-0000-0000-0000-000000000001','Beta Dental','beta dental','Dental'),
  ('d2a14000-0000-0000-0000-000000000003','d2a11000-0000-0000-0000-000000000002','Other Tenant','other tenant','Retail');

insert into public.campaigns(
  id,organization_id,name,territory,product_type,currency,
  publication_date,sales_deadline,artwork_deadline,proof_deadline,print_deadline,
  mailing_quantity,estimated_printing_cost_cents,estimated_postage_cost_cents,
  configured_slot_count,standard_slot_price_cents,category_exclusivity_enabled,status
) values
  ('d2a15000-0000-0000-0000-000000000001','d2a11000-0000-0000-0000-000000000001','Campaign A','A','Postcard','USD','2028-05-05','2028-05-01','2028-05-02','2028-05-03','2028-05-04',100,0,0,3,10000,false,'selling'),
  ('d2a15000-0000-0000-0000-000000000002','d2a11000-0000-0000-0000-000000000002','Campaign B','B','Postcard','USD','2028-05-05','2028-05-01','2028-05-02','2028-05-03','2028-05-04',100,0,0,1,10000,false,'selling');

insert into public.campaign_slots(id,organization_id,campaign_id,identifier,side_or_section,status,standard_price_cents,currency) values
  ('d2a16000-0000-0000-0000-000000000001','d2a11000-0000-0000-0000-000000000001','d2a15000-0000-0000-0000-000000000001','Slot 1','Front','reserved',10000,'USD'),
  ('d2a16000-0000-0000-0000-000000000002','d2a11000-0000-0000-0000-000000000001','d2a15000-0000-0000-0000-000000000001','Slot 2','Back','reserved',10000,'USD'),
  ('d2a16000-0000-0000-0000-000000000003','d2a11000-0000-0000-0000-000000000001','d2a15000-0000-0000-0000-000000000001','Slot 3','Inside','reserved',10000,'USD'),
  ('d2a16000-0000-0000-0000-000000000004','d2a11000-0000-0000-0000-000000000002','d2a15000-0000-0000-0000-000000000002','Slot 1','Front','reserved',10000,'USD');

insert into public.opportunities(id,organization_id,advertiser_id,campaign_id,assigned_membership_id,stage) values
  ('d2a17000-0000-0000-0000-000000000001','d2a11000-0000-0000-0000-000000000001','d2a14000-0000-0000-0000-000000000001','d2a15000-0000-0000-0000-000000000001','d2a12000-0000-0000-0000-000000000001','reserved'),
  ('d2a17000-0000-0000-0000-000000000002','d2a11000-0000-0000-0000-000000000001','d2a14000-0000-0000-0000-000000000002','d2a15000-0000-0000-0000-000000000001','d2a12000-0000-0000-0000-000000000001','reserved'),
  ('d2a17000-0000-0000-0000-000000000003','d2a11000-0000-0000-0000-000000000002','d2a14000-0000-0000-0000-000000000003','d2a15000-0000-0000-0000-000000000002','d2a12000-0000-0000-0000-000000000004','reserved');

insert into public.placements(id,organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency,category) values
  ('d2a18000-0000-0000-0000-000000000001','d2a11000-0000-0000-0000-000000000001','d2a15000-0000-0000-0000-000000000001','d2a16000-0000-0000-0000-000000000001','d2a14000-0000-0000-0000-000000000001','d2a17000-0000-0000-0000-000000000001','d2a12000-0000-0000-0000-000000000001','reserved',10000,'USD','Dental'),
  ('d2a18000-0000-0000-0000-000000000002','d2a11000-0000-0000-0000-000000000001','d2a15000-0000-0000-0000-000000000001','d2a16000-0000-0000-0000-000000000002','d2a14000-0000-0000-0000-000000000001','d2a17000-0000-0000-0000-000000000001','d2a12000-0000-0000-0000-000000000001','reserved',12000,'USD','Dental'),
  ('d2a18000-0000-0000-0000-000000000003','d2a11000-0000-0000-0000-000000000001','d2a15000-0000-0000-0000-000000000001','d2a16000-0000-0000-0000-000000000003','d2a14000-0000-0000-0000-000000000002','d2a17000-0000-0000-0000-000000000002','d2a12000-0000-0000-0000-000000000001','reserved',8000,'USD','Dental'),
  ('d2a18000-0000-0000-0000-000000000004','d2a11000-0000-0000-0000-000000000002','d2a15000-0000-0000-0000-000000000002','d2a16000-0000-0000-0000-000000000004','d2a14000-0000-0000-0000-000000000003','d2a17000-0000-0000-0000-000000000003','d2a12000-0000-0000-0000-000000000004','reserved',9000,'USD','Retail');

-- Relationship and invariant rejection tests.
select throws_ok(
  $$insert into public.placement_payment_requirements(organization_id,placement_id,advertiser_id,campaign_id,required_amount_cents,currency,requirement_basis,created_by_membership_id)
    values('d2a11000-0000-0000-0000-000000000001','d2a18000-0000-0000-0000-000000000004','d2a14000-0000-0000-0000-000000000001','d2a15000-0000-0000-0000-000000000001',9000,'USD','full_sale_price','d2a12000-0000-0000-0000-000000000001')$$,
  '23503', null,
  'cross-organization placement requirement is rejected'
);
select throws_ok(
  $$insert into public.placement_payment_requirements(organization_id,placement_id,advertiser_id,campaign_id,required_amount_cents,currency,requirement_basis,created_by_membership_id)
    values('d2a11000-0000-0000-0000-000000000001','d2a18000-0000-0000-0000-000000000001','d2a14000-0000-0000-0000-000000000002','d2a15000-0000-0000-0000-000000000001',10000,'USD','full_sale_price','d2a12000-0000-0000-0000-000000000001')$$,
  '23514', 'PLACEMENT_REQUIREMENT_INVARIANT_VIOLATION',
  'requirement advertiser mismatch is rejected'
);
select throws_ok(
  $$insert into public.placement_payment_requirements(organization_id,placement_id,advertiser_id,campaign_id,required_amount_cents,currency,requirement_basis,created_by_membership_id)
    values('d2a11000-0000-0000-0000-000000000001','d2a18000-0000-0000-0000-000000000001','d2a14000-0000-0000-0000-000000000001','d2a15000-0000-0000-0000-000000000001',9999,'USD','full_sale_price','d2a12000-0000-0000-0000-000000000001')$$,
  '23514', 'PLACEMENT_REQUIREMENT_INVARIANT_VIOLATION',
  'requirement amount must match placement sale price'
);
select throws_ok(
  $$insert into public.placement_payment_requirements(organization_id,placement_id,advertiser_id,campaign_id,required_amount_cents,currency,requirement_basis,created_by_membership_id)
    values('d2a11000-0000-0000-0000-000000000001','d2a18000-0000-0000-0000-000000000001','d2a14000-0000-0000-0000-000000000001','d2a15000-0000-0000-0000-000000000001',10000,'USD','full_sale_price','d2a12000-0000-0000-0000-000000000003')$$,
  '23514', 'INACTIVE_MEMBERSHIP_REFERENCE',
  'inactive membership reference is rejected'
);

select lives_ok(
  $$insert into public.placement_payment_requirements(id,organization_id,placement_id,advertiser_id,campaign_id,required_amount_cents,currency,requirement_basis,created_by_membership_id)
    values('d2a19000-0000-0000-0000-000000000001','d2a11000-0000-0000-0000-000000000001','d2a18000-0000-0000-0000-000000000001','d2a14000-0000-0000-0000-000000000001','d2a15000-0000-0000-0000-000000000001',10000,'USD','full_sale_price','d2a12000-0000-0000-0000-000000000001')$$,
  'valid requirement can be created'
);
select throws_ok(
  $$insert into public.placement_payment_requirements(organization_id,placement_id,advertiser_id,campaign_id,required_amount_cents,currency,requirement_basis,created_by_membership_id)
    values('d2a11000-0000-0000-0000-000000000001','d2a18000-0000-0000-0000-000000000001','d2a14000-0000-0000-0000-000000000001','d2a15000-0000-0000-0000-000000000001',10000,'USD','full_sale_price','d2a12000-0000-0000-0000-000000000001')$$,
  '23505', null,
  'duplicate requirement per placement is rejected'
);

select lives_ok(
  $$insert into public.placement_payment_requirements(id,organization_id,placement_id,advertiser_id,campaign_id,required_amount_cents,currency,requirement_basis,created_by_membership_id)
    values('d2a19000-0000-0000-0000-000000000002','d2a11000-0000-0000-0000-000000000001','d2a18000-0000-0000-0000-000000000002','d2a14000-0000-0000-0000-000000000001','d2a15000-0000-0000-0000-000000000001',12000,'USD','full_sale_price','d2a12000-0000-0000-0000-000000000001')$$,
  'second valid requirement can be created'
);
select lives_ok(
  $$insert into public.placement_payment_requirements(id,organization_id,placement_id,advertiser_id,campaign_id,required_amount_cents,currency,requirement_basis,created_by_membership_id)
    values('d2a19000-0000-0000-0000-000000000003','d2a11000-0000-0000-0000-000000000001','d2a18000-0000-0000-0000-000000000003','d2a14000-0000-0000-0000-000000000002','d2a15000-0000-0000-0000-000000000001',8000,'USD','full_sale_price','d2a12000-0000-0000-0000-000000000001')$$,
  'third valid requirement can be created'
);

select throws_ok(
  $$insert into public.payment_receipts(organization_id,advertiser_id,gross_amount_cents,currency,received_at,payment_method,recorded_by_membership_id)
    values('d2a11000-0000-0000-0000-000000000001','d2a14000-0000-0000-0000-000000000003',10000,'USD',now(),'ach','d2a12000-0000-0000-0000-000000000002')$$,
  '23503', null,
  'receipt cannot reference foreign advertiser'
);

select lives_ok(
  $$insert into public.payment_receipts(id,organization_id,advertiser_id,gross_amount_cents,currency,received_at,payment_method,recorded_by_membership_id)
    values('d2a1a000-0000-0000-0000-000000000001','d2a11000-0000-0000-0000-000000000001','d2a14000-0000-0000-0000-000000000001',15000,'USD',now(),'ach','d2a12000-0000-0000-0000-000000000002')$$,
  'receipt one recorded'
);
select lives_ok(
  $$insert into public.payment_receipts(id,organization_id,advertiser_id,gross_amount_cents,currency,received_at,payment_method,recorded_by_membership_id)
    values('d2a1a000-0000-0000-0000-000000000002','d2a11000-0000-0000-0000-000000000001','d2a14000-0000-0000-0000-000000000001',7000,'USD',now(),'card','d2a12000-0000-0000-0000-000000000002')$$,
  'receipt two recorded'
);

select throws_ok(
  $$insert into public.payment_allocations(organization_id,receipt_id,payment_requirement_id,placement_id,advertiser_id,allocated_amount_cents,allocated_by_membership_id)
    values('d2a11000-0000-0000-0000-000000000001','d2a1a000-0000-0000-0000-000000000001','d2a19000-0000-0000-0000-000000000001','d2a18000-0000-0000-0000-000000000001','d2a14000-0000-0000-0000-000000000002',1000,'d2a12000-0000-0000-0000-000000000002')$$,
  '23503', null,
  'allocation advertiser mismatch is rejected by composite relationship'
);
select throws_ok(
  $$insert into public.payment_allocations(organization_id,receipt_id,payment_requirement_id,placement_id,advertiser_id,allocated_amount_cents,allocated_by_membership_id)
    values('d2a11000-0000-0000-0000-000000000001','d2a1a000-0000-0000-0000-000000000001','d2a19000-0000-0000-0000-000000000001','d2a18000-0000-0000-0000-000000000001','d2a14000-0000-0000-0000-000000000001',16000,'d2a12000-0000-0000-0000-000000000002')$$,
  '23514', 'PAYMENT_RECEIPT_OVERALLOCATED',
  'allocation cannot exceed receipt amount'
);

select lives_ok(
  $$insert into public.payment_allocations(id,organization_id,receipt_id,payment_requirement_id,placement_id,advertiser_id,allocated_amount_cents,allocated_by_membership_id)
    values('d2a1b000-0000-0000-0000-000000000001','d2a11000-0000-0000-0000-000000000001','d2a1a000-0000-0000-0000-000000000001','d2a19000-0000-0000-0000-000000000001','d2a18000-0000-0000-0000-000000000001','d2a14000-0000-0000-0000-000000000001',6000,'d2a12000-0000-0000-0000-000000000002')$$,
  'first allocation recorded'
);
select lives_ok(
  $$insert into public.payment_allocations(id,organization_id,receipt_id,payment_requirement_id,placement_id,advertiser_id,allocated_amount_cents,allocated_by_membership_id)
    values('d2a1b000-0000-0000-0000-000000000002','d2a11000-0000-0000-0000-000000000001','d2a1a000-0000-0000-0000-000000000001','d2a19000-0000-0000-0000-000000000002','d2a18000-0000-0000-0000-000000000002','d2a14000-0000-0000-0000-000000000001',5000,'d2a12000-0000-0000-0000-000000000002')$$,
  'second allocation on same receipt recorded'
);

select throws_ok(
  $$insert into public.payment_allocations(organization_id,receipt_id,payment_requirement_id,placement_id,advertiser_id,allocated_amount_cents,allocated_by_membership_id)
    values('d2a11000-0000-0000-0000-000000000001','d2a1a000-0000-0000-0000-000000000001','d2a19000-0000-0000-0000-000000000003','d2a18000-0000-0000-0000-000000000003','d2a14000-0000-0000-0000-000000000002',1000,'d2a12000-0000-0000-0000-000000000002')$$,
  '23503', null,
  'receipt and requirement advertiser mismatch is rejected'
);

select lives_ok(
  $$insert into public.payment_receipt_clearances(id,organization_id,receipt_id,cleared_by_membership_id,cleared_at,clearance_reference)
    values('d2a1c000-0000-0000-0000-000000000001','d2a11000-0000-0000-0000-000000000001','d2a1a000-0000-0000-0000-000000000001','d2a12000-0000-0000-0000-000000000002',now(),'bank settled')$$,
  'receipt one clearance recorded'
);
select throws_ok(
  $$insert into public.payment_receipt_clearances(organization_id,receipt_id,cleared_by_membership_id,cleared_at)
    values('d2a11000-0000-0000-0000-000000000001','d2a1a000-0000-0000-0000-000000000001','d2a12000-0000-0000-0000-000000000002',now())$$,
  '23505', null,
  'duplicate receipt clearance is rejected'
);

select throws_ok(
  $$insert into public.payment_allocation_reversals(organization_id,payment_allocation_id,reversal_type,reversal_amount_cents,reason,recorded_by_membership_id,effective_at)
    values('d2a11000-0000-0000-0000-000000000001','d2a1b000-0000-0000-0000-000000000001','refund',7000,'refund too large','d2a12000-0000-0000-0000-000000000002',now())$$,
  '23514', 'PAYMENT_ALLOCATION_OVERREVERSED',
  'reversal cannot exceed allocation amount'
);

select lives_ok(
  $$insert into public.payment_allocation_reversals(id,organization_id,payment_allocation_id,reversal_type,reversal_amount_cents,reason,recorded_by_membership_id,effective_at)
    values('d2a1d000-0000-0000-0000-000000000001','d2a11000-0000-0000-0000-000000000001','d2a1b000-0000-0000-0000-000000000001','refund',1000,'client refund','d2a12000-0000-0000-0000-000000000002',now())$$,
  'refund reversal recorded'
);

select lives_ok(
  $$insert into public.placement_payment_waivers(id,organization_id,payment_requirement_id,placement_id,advertiser_id,waiving_membership_id,reason)
    values('d2a1e000-0000-0000-0000-000000000001','d2a11000-0000-0000-0000-000000000001','d2a19000-0000-0000-0000-000000000003','d2a18000-0000-0000-0000-000000000003','d2a14000-0000-0000-0000-000000000002','d2a12000-0000-0000-0000-000000000001','approved hardship waiver')$$,
  'waiver can be recorded'
);
select throws_ok(
  $$insert into public.placement_payment_waivers(organization_id,payment_requirement_id,placement_id,advertiser_id,waiving_membership_id,reason)
    values('d2a11000-0000-0000-0000-000000000001','d2a19000-0000-0000-0000-000000000003','d2a18000-0000-0000-0000-000000000003','d2a14000-0000-0000-0000-000000000002','d2a12000-0000-0000-0000-000000000001','second waiver')$$,
  '23505', null,
  'duplicate waiver is rejected'
);

-- Immutable update and delete protection.
select throws_ok($$update public.placement_payment_requirements set required_amount_cents = 1 where id = 'd2a19000-0000-0000-0000-000000000001'$$, '55000', 'PLACEMENT_PAYMENT_REQUIREMENT_IMMUTABLE', 'requirements are immutable');
select throws_ok($$delete from public.placement_payment_requirements where id = 'd2a19000-0000-0000-0000-000000000001'$$, '55000', 'PLACEMENT_PAYMENT_REQUIREMENT_IMMUTABLE', 'requirements cannot be deleted');
select throws_ok($$update public.payment_receipts set gross_amount_cents = 1 where id = 'd2a1a000-0000-0000-0000-000000000001'$$, '55000', 'PAYMENT_RECEIPT_IMMUTABLE', 'receipts are immutable');
select throws_ok($$update public.payment_receipt_clearances set clearance_reference = 'x' where id = 'd2a1c000-0000-0000-0000-000000000001'$$, '55000', 'PAYMENT_RECEIPT_CLEARANCE_IMMUTABLE', 'clearances are immutable');
select throws_ok($$update public.payment_allocations set allocated_amount_cents = 1 where id = 'd2a1b000-0000-0000-0000-000000000001'$$, '55000', 'PAYMENT_ALLOCATION_IMMUTABLE', 'allocations are immutable');
select throws_ok($$update public.payment_allocation_reversals set reversal_amount_cents = 1 where id = 'd2a1d000-0000-0000-0000-000000000001'$$, '55000', 'PAYMENT_ALLOCATION_REVERSAL_IMMUTABLE', 'reversals are immutable');
select throws_ok($$update public.placement_payment_waivers set reason = 'changed' where id = 'd2a1e000-0000-0000-0000-000000000001'$$, '55000', 'PLACEMENT_PAYMENT_WAIVER_IMMUTABLE', 'waivers are immutable');

-- Direct authenticated table mutation is denied.
set local role authenticated;
set local "request.jwt.claim.sub" = 'd2a10000-0000-0000-0000-000000000001';
select throws_ok(
  $$insert into public.payment_receipts(organization_id,advertiser_id,gross_amount_cents,currency,received_at,payment_method,recorded_by_membership_id)
    values('d2a11000-0000-0000-0000-000000000001','d2a14000-0000-0000-0000-000000000001',100,'USD',now(),'cash','d2a12000-0000-0000-0000-000000000001')$$,
  '42501', null,
  'authenticated direct receipt insert is denied'
);
select throws_ok(
  $$select * from public.calculate_placement_financial_clearance('d2a11000-0000-0000-0000-000000000001','d2a18000-0000-0000-0000-000000000001')$$,
  '42501', null,
  'authenticated cannot execute internal clearance function'
);
reset role;

-- Calculation behavior.
select results_eq(
  $$
    select requirement_satisfied::text || '|' || evidence_conflict_detected::text
    from public.calculate_placement_financial_clearance(
      'd2a11000-0000-0000-0000-000000000001',
      'd2a18000-0000-0000-0000-000000000004'
    )
  $$,
  array['false|true'::text],
  'missing requirement returns conflict-safe not-satisfied result'
);

select results_eq(
  $$
    select
      required_amount_cents::text || '|' ||
      gross_allocated_amount_cents::text || '|' ||
      cleared_allocated_amount_cents::text || '|' ||
      reversed_amount_cents::text || '|' ||
      net_cleared_allocated_amount_cents::text || '|' ||
      full_waiver_present::text || '|' ||
      requirement_satisfied::text || '|' ||
      evidence_conflict_detected::text
    from public.calculate_placement_financial_clearance(
      'd2a11000-0000-0000-0000-000000000001',
      'd2a18000-0000-0000-0000-000000000001'
    )
  $$,
  array['10000|6000|6000|1000|5000|false|false|false'::text],
  'cleared allocations and reversals stay scoped to their payment requirement'
);

select results_eq(
  $$
    select
      required_amount_cents::text || '|' ||
      gross_allocated_amount_cents::text || '|' ||
      cleared_allocated_amount_cents::text || '|' ||
      net_cleared_allocated_amount_cents::text || '|' ||
      requirement_satisfied::text
    from public.calculate_placement_financial_clearance(
      'd2a11000-0000-0000-0000-000000000001',
      'd2a18000-0000-0000-0000-000000000002'
    )
  $$,
  array['12000|5000|5000|5000|false'::text],
  'partial cleared allocation remains unsatisfied'
);

select results_eq(
  $$
    select
      required_amount_cents::text || '|' ||
      gross_allocated_amount_cents::text || '|' ||
      cleared_allocated_amount_cents::text || '|' ||
      net_cleared_allocated_amount_cents::text || '|' ||
      full_waiver_present::text || '|' ||
      requirement_satisfied::text
    from public.calculate_placement_financial_clearance(
      'd2a11000-0000-0000-0000-000000000001',
      'd2a18000-0000-0000-0000-000000000003'
    )
  $$,
  array['8000|0|0|0|true|true'::text],
  'waiver satisfies requirement without fabricating payment totals'
);

select lives_ok(
  $$insert into public.payment_receipts(id,organization_id,advertiser_id,gross_amount_cents,currency,received_at,payment_method,recorded_by_membership_id)
    values('d2a1a000-0000-0000-0000-000000000003','d2a11000-0000-0000-0000-000000000001','d2a14000-0000-0000-0000-000000000001',3000,'USD',now(),'check','d2a12000-0000-0000-0000-000000000002')$$,
  'third receipt recorded for overpayment case'
);
select lives_ok(
  $$insert into public.payment_allocations(id,organization_id,receipt_id,payment_requirement_id,placement_id,advertiser_id,allocated_amount_cents,allocated_by_membership_id)
    values('d2a1b000-0000-0000-0000-000000000003','d2a11000-0000-0000-0000-000000000001','d2a1a000-0000-0000-0000-000000000003','d2a19000-0000-0000-0000-000000000001','d2a18000-0000-0000-0000-000000000001','d2a14000-0000-0000-0000-000000000001',3000,'d2a12000-0000-0000-0000-000000000002')$$,
  'third allocation recorded'
);
select lives_ok(
  $$insert into public.payment_receipt_clearances(id,organization_id,receipt_id,cleared_by_membership_id,cleared_at)
    values('d2a1c000-0000-0000-0000-000000000002','d2a11000-0000-0000-0000-000000000001','d2a1a000-0000-0000-0000-000000000003','d2a12000-0000-0000-0000-000000000002',now())$$,
  'third receipt cleared'
);
select results_eq(
  $$
    select
      net_cleared_allocated_amount_cents::text || '|' || requirement_satisfied::text
    from public.calculate_placement_financial_clearance(
      'd2a11000-0000-0000-0000-000000000001',
      'd2a18000-0000-0000-0000-000000000001'
    )
  $$,
  array['8000|false'::text],
  'additional cleared allocation remains scoped and unsatisfied below the requirement'
);

select lives_ok(
  $$insert into public.payment_receipts(id,organization_id,advertiser_id,gross_amount_cents,currency,received_at,payment_method,recorded_by_membership_id)
    values('d2a1a000-0000-0000-0000-000000000004','d2a11000-0000-0000-0000-000000000001','d2a14000-0000-0000-0000-000000000001',2000,'USD',now(),'cash','d2a12000-0000-0000-0000-000000000002')$$,
  'unapplied receipt recorded'
);
select lives_ok(
  $$insert into public.payment_receipt_clearances(id,organization_id,receipt_id,cleared_by_membership_id,cleared_at)
    values('d2a1c000-0000-0000-0000-000000000003','d2a11000-0000-0000-0000-000000000001','d2a1a000-0000-0000-0000-000000000004','d2a12000-0000-0000-0000-000000000002',now())$$,
  'unapplied receipt cleared'
);
select results_eq(
  $$
    select net_cleared_allocated_amount_cents
    from public.calculate_placement_financial_clearance(
      'd2a11000-0000-0000-0000-000000000001',
      'd2a18000-0000-0000-0000-000000000002'
    )
  $$,
  array[5000::bigint],
  'unapplied cleared receipt contributes zero to unrelated placement'
);

select lives_ok(
  $$insert into public.payment_allocation_reversals(id,organization_id,payment_allocation_id,reversal_type,reversal_amount_cents,reason,recorded_by_membership_id,effective_at)
    values('d2a1d000-0000-0000-0000-000000000002','d2a11000-0000-0000-0000-000000000001','d2a1b000-0000-0000-0000-000000000002','dispute',4000,'network dispute','d2a12000-0000-0000-0000-000000000002',now())$$,
  'dispute reversal recorded'
);
select lives_ok(
  $$insert into public.payment_allocation_reversals(id,organization_id,payment_allocation_id,reversal_type,reversal_amount_cents,reason,recorded_by_membership_id,effective_at)
    values('d2a1d000-0000-0000-0000-000000000003','d2a11000-0000-0000-0000-000000000001','d2a1b000-0000-0000-0000-000000000002','chargeback',1000,'processor chargeback','d2a12000-0000-0000-0000-000000000002',now())$$,
  'chargeback reversal recorded'
);
select results_eq(
  $$
    select
      reversed_amount_cents::text || '|' ||
      net_cleared_allocated_amount_cents::text || '|' ||
      requirement_satisfied::text
    from public.calculate_placement_financial_clearance(
      'd2a11000-0000-0000-0000-000000000001',
      'd2a18000-0000-0000-0000-000000000002'
    )
  $$,
  array['5000|0|false'::text],
  'dispute and chargeback reduce net cleared contribution'
);

select lives_ok(
  $$insert into public.payment_receipts(id,organization_id,advertiser_id,gross_amount_cents,currency,received_at,payment_method,recorded_by_membership_id) values
    ('d2a1a000-0000-0000-0000-000000000005','d2a11000-0000-0000-0000-000000000001','d2a14000-0000-0000-0000-000000000001',9223372036854775807,'USD',now(),'ach','d2a12000-0000-0000-0000-000000000002'),
    ('d2a1a000-0000-0000-0000-000000000006','d2a11000-0000-0000-0000-000000000001','d2a14000-0000-0000-0000-000000000001',9223372036854775807,'USD',now(),'ach','d2a12000-0000-0000-0000-000000000002')$$,
  'maximum bigint receipts can be recorded independently'
);
select lives_ok(
  $$insert into public.payment_allocations(id,organization_id,receipt_id,payment_requirement_id,placement_id,advertiser_id,allocated_amount_cents,allocated_by_membership_id) values
    ('d2a1b000-0000-0000-0000-000000000005','d2a11000-0000-0000-0000-000000000001','d2a1a000-0000-0000-0000-000000000005','d2a19000-0000-0000-0000-000000000001','d2a18000-0000-0000-0000-000000000001','d2a14000-0000-0000-0000-000000000001',9223372036854775807,'d2a12000-0000-0000-0000-000000000002'),
    ('d2a1b000-0000-0000-0000-000000000006','d2a11000-0000-0000-0000-000000000001','d2a1a000-0000-0000-0000-000000000006','d2a19000-0000-0000-0000-000000000001','d2a18000-0000-0000-0000-000000000001','d2a14000-0000-0000-0000-000000000001',9223372036854775807,'d2a12000-0000-0000-0000-000000000002')$$,
  'maximum bigint allocations can be recorded on independent receipts'
);
select lives_ok(
  $$insert into public.payment_receipt_clearances(id,organization_id,receipt_id,cleared_by_membership_id,cleared_at) values
    ('d2a1c000-0000-0000-0000-000000000005','d2a11000-0000-0000-0000-000000000001','d2a1a000-0000-0000-0000-000000000005','d2a12000-0000-0000-0000-000000000002',now()),
    ('d2a1c000-0000-0000-0000-000000000006','d2a11000-0000-0000-0000-000000000001','d2a1a000-0000-0000-0000-000000000006','d2a12000-0000-0000-0000-000000000002',now())$$,
  'maximum bigint allocation receipts can be cleared'
);
select results_eq(
  $$
    select
      (gross_allocated_amount_cents is null)::text || '|' ||
      (cleared_allocated_amount_cents is null)::text || '|' ||
      (net_cleared_allocated_amount_cents is null)::text || '|' ||
      requirement_satisfied::text || '|' ||
      evidence_conflict_detected::text
    from public.calculate_placement_financial_clearance(
      'd2a11000-0000-0000-0000-000000000001',
      'd2a18000-0000-0000-0000-000000000001'
    )
  $$,
  array['true|true|true|false|true'::text],
  'aggregate bigint overflow returns a conflict-safe result instead of raising'
);

select * from finish();
rollback;

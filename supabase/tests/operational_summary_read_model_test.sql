begin;
create extension if not exists pgtap;
select no_plan();

select has_function(
  'public', 'get_operational_summary', array['uuid'],
  'operational summary RPC exists with one organization overload'
);
select is(
  pg_catalog.pg_get_function_arguments(
    'public.get_operational_summary(uuid)'::regprocedure
  ),
  'p_org_id uuid',
  'summary RPC signature is exact'
);
select is(
  pg_catalog.pg_get_function_result(
    'public.get_operational_summary(uuid)'::regprocedure
  ),
  'TABLE(summary_code text, kind text, display_label text, count bigint)',
  'summary RPC return schema is exact'
);
select is_definer(
  'public', 'get_operational_summary', array['uuid'],
  'summary RPC is SECURITY DEFINER'
);
select is(
  (
    select pg_catalog.pg_get_userbyid(procedure.proowner)
    from pg_catalog.pg_proc as procedure
    where procedure.oid = 'public.get_operational_summary(uuid)'::regprocedure
  ),
  'postgres',
  'summary RPC owner is postgres'
);
select is(
  (
    select procedure.proconfig
    from pg_catalog.pg_proc as procedure
    where procedure.oid = 'public.get_operational_summary(uuid)'::regprocedure
  ),
  array['search_path=""']::text[],
  'summary RPC has an empty search path'
);
select is(
  (
    select procedure.provolatile
    from pg_catalog.pg_proc as procedure
    where procedure.oid = 'public.get_operational_summary(uuid)'::regprocedure
  ),
  's'::"char",
  'summary RPC is STABLE'
);
select function_privs_are(
  'public', 'get_operational_summary', array['uuid'],
  'anon', array[]::text[], 'anon cannot execute summary RPC'
);
select function_privs_are(
  'public', 'get_operational_summary', array['uuid'],
  'authenticated', array['EXECUTE'],
  'authenticated can execute summary RPC'
);
select function_privs_are(
  'public', 'get_operational_summary', array['uuid'],
  'service_role', array[]::text[],
  'service role cannot execute summary RPC'
);
select ok(
  (
    select procedure.prosrc !~* '\mexecute\M'
    from pg_catalog.pg_proc as procedure
    where procedure.oid = 'public.get_operational_summary(uuid)'::regprocedure
  ),
  'summary RPC has no dynamic SQL'
);

insert into auth.users(id, email, encrypted_password, raw_user_meta_data, created_at, updated_at)
values
  ('f2000000-0000-0000-0000-000000000001','f2-owner@example.com','x','{}',now(),now()),
  ('f2000000-0000-0000-0000-000000000002','f2-admin@example.com','x','{}',now(),now()),
  ('f2000000-0000-0000-0000-000000000003','f2-finance@example.com','x','{}',now(),now()),
  ('f2000000-0000-0000-0000-000000000004','f2-manager@example.com','x','{}',now(),now()),
  ('f2000000-0000-0000-0000-000000000005','f2-designer@example.com','x','{}',now(),now()),
  ('f2000000-0000-0000-0000-000000000006','f2-sales@example.com','x','{}',now(),now()),
  ('f2000000-0000-0000-0000-000000000007','f2-advertiser@example.com','x','{}',now(),now()),
  ('f2000000-0000-0000-0000-000000000008','f2-inactive@example.com','x','{}',now(),now()),
  ('f2000000-0000-0000-0000-000000000009','f2-foreign@example.com','x','{}',now(),now());

insert into public.organizations(id, name, default_currency, status)
values
  ('f2100000-0000-0000-0000-000000000001','F2 Primary','USD','active'),
  ('f2100000-0000-0000-0000-000000000002','F2 Foreign','USD','active');

insert into public.organization_memberships(id, organization_id, user_id, role, status)
values
  ('f2200000-0000-0000-0000-000000000001','f2100000-0000-0000-0000-000000000001','f2000000-0000-0000-0000-000000000001','owner','active'),
  ('f2200000-0000-0000-0000-000000000002','f2100000-0000-0000-0000-000000000001','f2000000-0000-0000-0000-000000000002','administrator','active'),
  ('f2200000-0000-0000-0000-000000000003','f2100000-0000-0000-0000-000000000001','f2000000-0000-0000-0000-000000000003','finance','active'),
  ('f2200000-0000-0000-0000-000000000004','f2100000-0000-0000-0000-000000000001','f2000000-0000-0000-0000-000000000004','sales_manager','active'),
  ('f2200000-0000-0000-0000-000000000005','f2100000-0000-0000-0000-000000000001','f2000000-0000-0000-0000-000000000005','designer','active'),
  ('f2200000-0000-0000-0000-000000000006','f2100000-0000-0000-0000-000000000001','f2000000-0000-0000-0000-000000000006','salesperson','active'),
  ('f2200000-0000-0000-0000-000000000007','f2100000-0000-0000-0000-000000000001','f2000000-0000-0000-0000-000000000007','advertiser','active'),
  ('f2200000-0000-0000-0000-000000000008','f2100000-0000-0000-0000-000000000001','f2000000-0000-0000-0000-000000000008','owner','archived'),
  ('f2200000-0000-0000-0000-000000000009','f2100000-0000-0000-0000-000000000002','f2000000-0000-0000-0000-000000000009','owner','active');

insert into public.profiles(id, normalized_email, active_organization_id, status)
values
  ('f2000000-0000-0000-0000-000000000001','f2-owner@example.com','f2100000-0000-0000-0000-000000000001','active'),
  ('f2000000-0000-0000-0000-000000000002','f2-admin@example.com','f2100000-0000-0000-0000-000000000001','active'),
  ('f2000000-0000-0000-0000-000000000003','f2-finance@example.com','f2100000-0000-0000-0000-000000000001','active'),
  ('f2000000-0000-0000-0000-000000000004','f2-manager@example.com','f2100000-0000-0000-0000-000000000001','active'),
  ('f2000000-0000-0000-0000-000000000005','f2-designer@example.com','f2100000-0000-0000-0000-000000000001','active'),
  ('f2000000-0000-0000-0000-000000000006','f2-sales@example.com','f2100000-0000-0000-0000-000000000001','active'),
  ('f2000000-0000-0000-0000-000000000007','f2-advertiser@example.com','f2100000-0000-0000-0000-000000000001','active'),
  ('f2000000-0000-0000-0000-000000000008','f2-inactive@example.com','f2100000-0000-0000-0000-000000000001','archived'),
  ('f2000000-0000-0000-0000-000000000009','f2-foreign@example.com','f2100000-0000-0000-0000-000000000002','active');

insert into public.advertisers(id, organization_id, name, normalized_name, category, status)
values
  ('f2400000-0000-0000-0000-000000000001','f2100000-0000-0000-0000-000000000001','Atlas A','atlas a','dental','active'),
  ('f2400000-0000-0000-0000-000000000002','f2100000-0000-0000-0000-000000000001','Atlas B','atlas b','home','active');

insert into public.campaigns(
  id, organization_id, name, territory, product_type, currency,
  publication_date, sales_deadline, artwork_deadline, proof_deadline,
  print_deadline, mailing_quantity, estimated_printing_cost_cents,
  estimated_postage_cost_cents, configured_slot_count,
  standard_slot_price_cents, category_exclusivity_enabled, status
)
values
  ('f2500000-0000-0000-0000-000000000001','f2100000-0000-0000-0000-000000000001','F2 Proofing','OH','mailer','USD','2028-03-05','2028-03-01','2028-03-02','2028-03-03','2028-03-04',100,1000,1000,2,10000,false,'proofing'),
  ('f2500000-0000-0000-0000-000000000002','f2100000-0000-0000-0000-000000000001','F2 Selling','OH','mailer','USD','2028-03-05','2028-03-01','2028-03-02','2028-03-03','2028-03-04',100,1000,1000,2,10000,false,'selling'),
  ('f2500000-0000-0000-0000-000000000003','f2100000-0000-0000-0000-000000000001','F2 Ready','OH','mailer','USD','2028-03-05','2028-03-01','2028-03-02','2028-03-03','2028-03-04',100,1000,1000,1,10000,false,'ready_for_print'),
  ('f2500000-0000-0000-0000-000000000004','f2100000-0000-0000-0000-000000000001','F2 Sent','OH','mailer','USD','2028-03-05','2028-03-01','2028-03-02','2028-03-03','2028-03-04',100,1000,1000,1,10000,false,'sent_to_printer'),
  ('f2500000-0000-0000-0000-000000000005','f2100000-0000-0000-0000-000000000001','F2 Mailed','OH','mailer','USD','2028-03-05','2028-03-01','2028-03-02','2028-03-03','2028-03-04',100,1000,1000,1,10000,false,'mailed_or_published'),
  ('f2500000-0000-0000-0000-000000000006','f2100000-0000-0000-0000-000000000001','F2 Completed','OH','mailer','USD','2028-03-05','2028-03-01','2028-03-02','2028-03-03','2028-03-04',100,1000,1000,1,10000,false,'completed'),
  ('f2500000-0000-0000-0000-000000000007','f2100000-0000-0000-0000-000000000001','F2 Canceled','OH','mailer','USD','2028-03-05','2028-03-01','2028-03-02','2028-03-03','2028-03-04',100,1000,1000,1,10000,false,'canceled');

insert into public.campaign_slots(
  id, organization_id, campaign_id, identifier, side_or_section,
  status, standard_price_cents, currency
)
values
  ('f2600000-0000-0000-0000-000000000001','f2100000-0000-0000-0000-000000000001','f2500000-0000-0000-0000-000000000001','A1','Front','sold',10000,'USD'),
  ('f2600000-0000-0000-0000-000000000002','f2100000-0000-0000-0000-000000000001','f2500000-0000-0000-0000-000000000001','A2','Back','sold',10000,'USD'),
  ('f2600000-0000-0000-0000-000000000003','f2100000-0000-0000-0000-000000000001','f2500000-0000-0000-0000-000000000002','B1','Front','available',10000,'USD'),
  ('f2600000-0000-0000-0000-000000000004','f2100000-0000-0000-0000-000000000001','f2500000-0000-0000-0000-000000000002','B2','Back','reserved',10000,'USD'),
  ('f2600000-0000-0000-0000-000000000005','f2100000-0000-0000-0000-000000000001','f2500000-0000-0000-0000-000000000003','C1','Front','sold',10000,'USD'),
  ('f2600000-0000-0000-0000-000000000006','f2100000-0000-0000-0000-000000000001','f2500000-0000-0000-0000-000000000004','D1','Front','sold',10000,'USD'),
  ('f2600000-0000-0000-0000-000000000007','f2100000-0000-0000-0000-000000000001','f2500000-0000-0000-0000-000000000005','E1','Front','sold',10000,'USD'),
  ('f2600000-0000-0000-0000-000000000008','f2100000-0000-0000-0000-000000000001','f2500000-0000-0000-0000-000000000006','F1','Front','sold',10000,'USD');

insert into public.opportunities(
  id, organization_id, advertiser_id, campaign_id, assigned_membership_id, stage
)
values
  ('f2700000-0000-0000-0000-000000000001','f2100000-0000-0000-0000-000000000001','f2400000-0000-0000-0000-000000000001','f2500000-0000-0000-0000-000000000001','f2200000-0000-0000-0000-000000000006','won'),
  ('f2700000-0000-0000-0000-000000000002','f2100000-0000-0000-0000-000000000001','f2400000-0000-0000-0000-000000000002','f2500000-0000-0000-0000-000000000002','f2200000-0000-0000-0000-000000000006','reserved');

insert into public.placements(
  id, organization_id, campaign_id, campaign_slot_id, advertiser_id,
  opportunity_id, assigned_membership_id, status, sale_price_cents, currency,
  artwork_status
)
values
  ('f2800000-0000-0000-0000-000000000001','f2100000-0000-0000-0000-000000000001','f2500000-0000-0000-0000-000000000001','f2600000-0000-0000-0000-000000000001','f2400000-0000-0000-0000-000000000001','f2700000-0000-0000-0000-000000000001','f2200000-0000-0000-0000-000000000006','confirmed',10000,'USD','print_ready'),
  ('f2800000-0000-0000-0000-000000000002','f2100000-0000-0000-0000-000000000001','f2500000-0000-0000-0000-000000000002','f2600000-0000-0000-0000-000000000004','f2400000-0000-0000-0000-000000000002','f2700000-0000-0000-0000-000000000002','f2200000-0000-0000-0000-000000000006','reserved',10000,'USD','requested');

insert into public.placement_payment_requirements(
  id, organization_id, placement_id, advertiser_id, campaign_id,
  required_amount_cents, currency, requirement_basis, created_by_membership_id
)
values
  ('f2900000-0000-0000-0000-000000000001','f2100000-0000-0000-0000-000000000001','f2800000-0000-0000-0000-000000000001','f2400000-0000-0000-0000-000000000001','f2500000-0000-0000-0000-000000000001',10000,'USD','full_sale_price','f2200000-0000-0000-0000-000000000003'),
  ('f2900000-0000-0000-0000-000000000002','f2100000-0000-0000-0000-000000000001','f2800000-0000-0000-0000-000000000002','f2400000-0000-0000-0000-000000000002','f2500000-0000-0000-0000-000000000002',10000,'USD','full_sale_price','f2200000-0000-0000-0000-000000000003');

insert into public.payment_receipts(
  id, organization_id, advertiser_id, gross_amount_cents, currency,
  received_at, payment_method, recorded_by_membership_id
)
values
  ('f2a00000-0000-0000-0000-000000000001','f2100000-0000-0000-0000-000000000001','f2400000-0000-0000-0000-000000000001',10000,'USD',now(),'ach','f2200000-0000-0000-0000-000000000003');

insert into public.payment_receipt_clearances(
  id, organization_id, receipt_id, cleared_by_membership_id, cleared_at
)
values
  ('f2b00000-0000-0000-0000-000000000001','f2100000-0000-0000-0000-000000000001','f2a00000-0000-0000-0000-000000000001','f2200000-0000-0000-0000-000000000003',now());

insert into public.payment_allocations(
  id, organization_id, receipt_id, payment_requirement_id, placement_id,
  advertiser_id, allocated_amount_cents, allocated_by_membership_id
)
values
  ('f2c00000-0000-0000-0000-000000000001','f2100000-0000-0000-0000-000000000001','f2a00000-0000-0000-0000-000000000001','f2900000-0000-0000-0000-000000000001','f2800000-0000-0000-0000-000000000001','f2400000-0000-0000-0000-000000000001',10000,'f2200000-0000-0000-0000-000000000003');

insert into public.campaign_production_releases(
  id, organization_id, campaign_id, operation_id, source_status,
  target_status, releasing_membership_id
)
values
  ('f2d00000-0000-0000-0000-000000000001','f2100000-0000-0000-0000-000000000001','f2500000-0000-0000-0000-000000000003','f2e00000-0000-0000-0000-000000000001','proofing','ready_for_print','f2200000-0000-0000-0000-000000000001'),
  ('f2d00000-0000-0000-0000-000000000002','f2100000-0000-0000-0000-000000000001','f2500000-0000-0000-0000-000000000004','f2e00000-0000-0000-0000-000000000002','proofing','ready_for_print','f2200000-0000-0000-0000-000000000001'),
  ('f2d00000-0000-0000-0000-000000000003','f2100000-0000-0000-0000-000000000001','f2500000-0000-0000-0000-000000000006','f2e00000-0000-0000-0000-000000000003','proofing','ready_for_print','f2200000-0000-0000-0000-000000000001');

insert into public.campaign_production_packages(
  id, organization_id, campaign_id, campaign_production_release_id, operation_id,
  package_version, manifest_version, manifest_json, manifest_sha256_checksum,
  package_fingerprint_sha256_checksum, asset_count, total_asset_bytes,
  creating_membership_id
)
values
  ('f2f00000-0000-0000-0000-000000000001','f2100000-0000-0000-0000-000000000001','f2500000-0000-0000-0000-000000000003','f2d00000-0000-0000-0000-000000000001','f3000000-0000-0000-0000-000000000001',1,'atlas.production-manifest.v1','{}','aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa','bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',1,1000,'f2200000-0000-0000-0000-000000000001'),
  ('f2f00000-0000-0000-0000-000000000002','f2100000-0000-0000-0000-000000000001','f2500000-0000-0000-0000-000000000004','f2d00000-0000-0000-0000-000000000002','f3000000-0000-0000-0000-000000000002',1,'atlas.production-manifest.v1','{}','cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc','dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd',1,1000,'f2200000-0000-0000-0000-000000000001'),
  ('f2f00000-0000-0000-0000-000000000003','f2100000-0000-0000-0000-000000000001','f2500000-0000-0000-0000-000000000006','f2d00000-0000-0000-0000-000000000003','f3000000-0000-0000-0000-000000000003',1,'atlas.production-manifest.v1','{}','eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee','ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff',1,1000,'f2200000-0000-0000-0000-000000000001');

-- This read-model fixture deliberately omits package child/Storage evidence.
set local session_replication_role = replica;
insert into public.campaign_printer_submissions(
  id, organization_id, campaign_id, campaign_production_release_id,
  campaign_production_package_id, operation_id, source_status, target_status,
  submitting_membership_id, submission_method, printer_name,
  request_fingerprint_sha256_checksum
)
values
  ('f3100000-0000-0000-0000-000000000001','f2100000-0000-0000-0000-000000000001','f2500000-0000-0000-0000-000000000004','f2d00000-0000-0000-0000-000000000002','f2f00000-0000-0000-0000-000000000002','f3200000-0000-0000-0000-000000000001','ready_for_print','sent_to_printer','f2200000-0000-0000-0000-000000000001','email','Print Shop A','1111111111111111111111111111111111111111111111111111111111111111'),
  ('f3100000-0000-0000-0000-000000000002','f2100000-0000-0000-0000-000000000001','f2500000-0000-0000-0000-000000000006','f2d00000-0000-0000-0000-000000000003','f2f00000-0000-0000-0000-000000000003','f3200000-0000-0000-0000-000000000002','ready_for_print','sent_to_printer','f2200000-0000-0000-0000-000000000001','printer_portal','Print Shop B','2222222222222222222222222222222222222222222222222222222222222222');
set local session_replication_role = origin;

create function pg_temp.summary_codes(uid uuid, org_id uuid)
returns text[]
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_codes text[];
begin
  perform set_config('request.jwt.claim.sub', uid::text, true);
  select coalesce(array_agg(row.summary_code), array[]::text[])
  into v_codes
  from public.get_operational_summary(org_id) as row;
  return v_codes;
end $$;

create function pg_temp.summary_count(uid uuid, org_id uuid, code text)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_value bigint;
begin
  perform set_config('request.jwt.claim.sub', uid::text, true);
  select row.count
  into v_value
  from public.get_operational_summary(org_id) as row
  where row.summary_code = code;
  return coalesce(v_value, -1);
end $$;

select throws_ok(
  $$select * from public.get_operational_summary('f2100000-0000-0000-0000-000000000001'::uuid)$$,
  '28000',
  'AUTH_REQUIRED',
  'unauthenticated actors are denied'
);

select throws_ok(
  $$select pg_temp.summary_codes('f2000000-0000-0000-0000-000000000008'::uuid,'f2100000-0000-0000-0000-000000000001'::uuid)$$,
  '42501',
  'NOT_AUTHORIZED',
  'inactive profiles are denied'
);

select throws_ok(
  $$select pg_temp.summary_codes('f2000000-0000-0000-0000-000000000007'::uuid,'f2100000-0000-0000-0000-000000000001'::uuid)$$,
  '42501',
  'NOT_AUTHORIZED',
  'advertiser role is denied'
);

select throws_ok(
  $$select pg_temp.summary_codes('f2000000-0000-0000-0000-000000000009'::uuid,'f2100000-0000-0000-0000-000000000001'::uuid)$$,
  '42501',
  'NOT_AUTHORIZED',
  'foreign tenant membership is denied'
);

select is(
  pg_temp.summary_codes(
    'f2000000-0000-0000-0000-000000000001'::uuid,
    'f2100000-0000-0000-0000-000000000001'::uuid
  ),
  array[
    'active_campaigns',
    'inventory_finalized',
    'artwork_print_ready',
    'financially_satisfied_placements',
    'production_packages_prepared',
    'printer_handoffs_recorded',
    'mailed_or_published_campaigns'
  ]::text[],
  'owner receives complete role-safe projection in deterministic order'
);

select is(
  pg_temp.summary_codes(
    'f2000000-0000-0000-0000-000000000002'::uuid,
    'f2100000-0000-0000-0000-000000000001'::uuid
  ),
  array[
    'active_campaigns',
    'inventory_finalized',
    'artwork_print_ready',
    'financially_satisfied_placements',
    'production_packages_prepared',
    'printer_handoffs_recorded',
    'mailed_or_published_campaigns'
  ]::text[],
  'administrator receives complete role-safe projection'
);

select is(
  pg_temp.summary_codes(
    'f2000000-0000-0000-0000-000000000003'::uuid,
    'f2100000-0000-0000-0000-000000000001'::uuid
  ),
  array[
    'active_campaigns',
    'financially_satisfied_placements'
  ]::text[],
  'finance receives only finance-safe summary projection'
);

select is(
  pg_temp.summary_codes(
    'f2000000-0000-0000-0000-000000000004'::uuid,
    'f2100000-0000-0000-0000-000000000001'::uuid
  ),
  array[
    'active_campaigns',
    'inventory_finalized',
    'artwork_print_ready',
    'production_packages_prepared',
    'printer_handoffs_recorded'
  ]::text[],
  'sales manager receives sales/artwork/production projection without precise finance counts'
);

select is(
  pg_temp.summary_codes(
    'f2000000-0000-0000-0000-000000000005'::uuid,
    'f2100000-0000-0000-0000-000000000001'::uuid
  ),
  array[
    'active_campaigns',
    'artwork_print_ready',
    'production_packages_prepared',
    'printer_handoffs_recorded',
    'mailed_or_published_campaigns'
  ]::text[],
  'designer receives artwork/production projection without precise finance counts'
);

select is(
  pg_temp.summary_codes(
    'f2000000-0000-0000-0000-000000000006'::uuid,
    'f2100000-0000-0000-0000-000000000001'::uuid
  ),
  array[]::text[],
  'salesperson receives no organization-wide summary projection in F2'
);

select is(
  pg_temp.summary_count(
    'f2000000-0000-0000-0000-000000000001'::uuid,
    'f2100000-0000-0000-0000-000000000001'::uuid,
    'active_campaigns'
  ),
  5::bigint,
  'active_campaigns counts nonterminal campaigns only'
);

select is(
  pg_temp.summary_count(
    'f2000000-0000-0000-0000-000000000001'::uuid,
    'f2100000-0000-0000-0000-000000000001'::uuid,
    'inventory_finalized'
  ),
  4::bigint,
  'inventory_finalized counts campaigns without unresolved active slots'
);

select is(
  pg_temp.summary_count(
    'f2000000-0000-0000-0000-000000000001'::uuid,
    'f2100000-0000-0000-0000-000000000001'::uuid,
    'artwork_print_ready'
  ),
  1::bigint,
  'artwork_print_ready counts active print-ready placement evidence'
);

select is(
  pg_temp.summary_count(
    'f2000000-0000-0000-0000-000000000001'::uuid,
    'f2100000-0000-0000-0000-000000000001'::uuid,
    'financially_satisfied_placements'
  ),
  1::bigint,
  'financially_satisfied_placements counts authoritative satisfied financial evidence'
);

select is(
  pg_temp.summary_count(
    'f2000000-0000-0000-0000-000000000001'::uuid,
    'f2100000-0000-0000-0000-000000000001'::uuid,
    'production_packages_prepared'
  ),
  3::bigint,
  'production_packages_prepared counts package evidence across relevant production states'
);

select is(
  pg_temp.summary_count(
    'f2000000-0000-0000-0000-000000000001'::uuid,
    'f2100000-0000-0000-0000-000000000001'::uuid,
    'printer_handoffs_recorded'
  ),
  2::bigint,
  'printer_handoffs_recorded counts immutable printer handoff evidence'
);

select is(
  pg_temp.summary_count(
    'f2000000-0000-0000-0000-000000000001'::uuid,
    'f2100000-0000-0000-0000-000000000001'::uuid,
    'mailed_or_published_campaigns'
  ),
  2::bigint,
  'mailed_or_published_campaigns counts lifecycle-complete campaign states'
);

select ok(
  (
    select pg_catalog.count(*) > 0
    from public.get_operational_summary('f2100000-0000-0000-0000-000000000001'::uuid) as row
    where pg_typeof(row.count)::text = 'bigint'
  ),
  'summary count column is bigint'
);

select * from finish();
rollback;

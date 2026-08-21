begin;
create extension if not exists pgtap;
select no_plan();

-- Exact read-RPC catalog contracts.
select has_function('public','list_placement_financial_statuses',array['uuid'],'placement status read RPC exists');
select has_function('public','list_payment_receipt_summaries',array['uuid'],'receipt summary read RPC exists');
select has_function('public','list_payment_allocation_summaries',array['uuid'],'allocation summary read RPC exists');
select has_function('public','list_payment_advertiser_options',array['uuid'],'advertiser options read RPC exists');

select is(
  pg_catalog.pg_get_function_result('public.list_placement_financial_statuses(uuid)'::regprocedure),
  'TABLE(placement_id uuid, advertiser_id uuid, advertiser_name text, campaign_id uuid, campaign_name text, campaign_status campaign_status, campaign_slot_id uuid, slot_identifier text, placement_status placement_status, sale_price_cents bigint, currency text, payment_requirement_id uuid, requirement_present boolean, required_amount_cents bigint, gross_allocated_amount_cents bigint, cleared_allocated_amount_cents bigint, reversed_amount_cents bigint, net_cleared_allocated_amount_cents bigint, full_waiver_present boolean, requirement_satisfied boolean, evidence_conflict_detected boolean)',
  'placement status result schema is exact'
);
select is(
  pg_catalog.pg_get_function_result('public.list_payment_receipt_summaries(uuid)'::regprocedure),
  'TABLE(receipt_id uuid, advertiser_id uuid, advertiser_name text, gross_amount_cents bigint, currency text, payment_method text, received_at timestamp with time zone, cleared boolean, cleared_at timestamp with time zone, total_allocated_amount_cents bigint, remaining_allocatable_amount_cents bigint, allocation_count bigint)',
  'receipt summary result schema is exact'
);
select is(
  pg_catalog.pg_get_function_result('public.list_payment_allocation_summaries(uuid)'::regprocedure),
  'TABLE(payment_allocation_id uuid, receipt_id uuid, placement_id uuid, payment_requirement_id uuid, advertiser_id uuid, advertiser_name text, campaign_id uuid, campaign_name text, campaign_slot_id uuid, slot_identifier text, allocated_amount_cents bigint, currency text, receipt_cleared boolean, cleared_at timestamp with time zone, reversed_amount_cents bigint, remaining_reversible_amount_cents bigint, reversal_count bigint, allocation_created_at timestamp with time zone)',
  'allocation summary result schema is exact'
);
select is(
  pg_catalog.pg_get_function_result('public.list_payment_advertiser_options(uuid)'::regprocedure),
  'TABLE(advertiser_id uuid, advertiser_name text)',
  'advertiser options result schema is exact'
);

select is_definer('public',function_name,array['uuid'],function_name||' is SECURITY DEFINER')
from (values
  ('list_placement_financial_statuses'),
  ('list_payment_receipt_summaries'),
  ('list_payment_allocation_summaries'),
  ('list_payment_advertiser_options')
) as functions(function_name);
select is(
  (select pg_catalog.count(*)
   from pg_catalog.pg_proc as procedure
   join pg_catalog.pg_namespace as namespace on namespace.oid = procedure.pronamespace
   where namespace.nspname = 'public'
     and procedure.proname in (
       'list_placement_financial_statuses',
       'list_payment_receipt_summaries',
       'list_payment_allocation_summaries',
       'list_payment_advertiser_options'
     )
     and pg_catalog.pg_get_userbyid(procedure.proowner) = 'postgres'),
  4::bigint,
  'all financial read RPCs are postgres-owned'
);
select is(
  (select pg_catalog.count(*)
   from pg_catalog.pg_proc as procedure
   join pg_catalog.pg_namespace as namespace on namespace.oid = procedure.pronamespace
   where namespace.nspname = 'public'
     and procedure.proname in (
       'list_placement_financial_statuses',
       'list_payment_receipt_summaries',
       'list_payment_allocation_summaries',
       'list_payment_advertiser_options'
     )
     and procedure.proconfig = array['search_path=""']::text[]),
  4::bigint,
  'all financial read RPCs have empty search paths'
);
select is(
  (select pg_catalog.count(*)
   from pg_catalog.pg_proc as procedure
   join pg_catalog.pg_namespace as namespace on namespace.oid = procedure.pronamespace
   where namespace.nspname = 'public'
     and procedure.proname in (
       'list_placement_financial_statuses',
       'list_payment_receipt_summaries',
       'list_payment_allocation_summaries',
       'list_payment_advertiser_options'
     )),
  4::bigint,
  'financial read RPCs have no overloads'
);

select function_privs_are('public',function_name,array['uuid'],'authenticated',array['EXECUTE'],function_name||' is executable by authenticated only')
from (values
  ('list_placement_financial_statuses'),
  ('list_payment_receipt_summaries'),
  ('list_payment_allocation_summaries'),
  ('list_payment_advertiser_options')
) as functions(function_name);
select ok(
  not pg_catalog.has_function_privilege(role_name, 'public.'||function_name||'(uuid)', 'EXECUTE'),
  role_name||' cannot execute '||function_name
)
from (values ('public'),('anon'),('service_role')) as roles(role_name)
cross join (values
  ('list_placement_financial_statuses'),
  ('list_payment_receipt_summaries'),
  ('list_payment_allocation_summaries'),
  ('list_payment_advertiser_options')
) as functions(function_name);

-- The detailed-table and Storage boundaries remain unchanged.
select ok(
  (select relation.relrowsecurity
   from pg_catalog.pg_class as relation
   where relation.oid = ('public.'||table_name)::regclass),
  table_name||' retains RLS'
)
from (values
  ('placement_payment_requirements'),('payment_receipts'),
  ('payment_receipt_clearances'),('payment_allocations'),
  ('payment_allocation_reversals'),('placement_payment_waivers')
) as tables(table_name);
select policies_are('public',table_name,array[]::text[],table_name||' retains zero browser-readable policies')
from (values
  ('placement_payment_requirements'),('payment_receipts'),
  ('payment_receipt_clearances'),('payment_allocations'),
  ('payment_allocation_reversals'),('placement_payment_waivers')
) as tables(table_name);
select table_privs_are('public',table_name,role_name,array[]::text[],role_name||' has no privileges on '||table_name)
from (values ('authenticated'),('service_role')) as roles(role_name)
cross join (values
  ('placement_payment_requirements'),('payment_receipts'),
  ('payment_receipt_clearances'),('payment_allocations'),
  ('payment_allocation_reversals'),('placement_payment_waivers')
) as tables(table_name);
select trigger_is('public',table_name,trigger_name,'public','reject_financial_evidence_mutation',table_name||' remains immutable')
from (values
  ('placement_payment_requirements','placement_payment_requirements_reject_mutation'),
  ('payment_receipts','payment_receipts_reject_mutation'),
  ('payment_receipt_clearances','payment_receipt_clearances_reject_mutation'),
  ('payment_allocations','payment_allocations_reject_mutation'),
  ('payment_allocation_reversals','payment_allocation_reversals_reject_mutation'),
  ('placement_payment_waivers','placement_payment_waivers_reject_mutation')
) as triggers(table_name,trigger_name);
select trigger_is('public','payment_allocations','payment_allocations_validate','public','validate_payment_allocation','allocation aggregate validation remains');
select trigger_is('public','payment_allocation_reversals','payment_allocation_reversals_validate','public','validate_payment_allocation_reversal','reversal aggregate validation remains');
select policies_are('storage','objects',array['artwork_asset_intakes_exact_insert'],'Storage policy inventory remains exactly the accepted artwork-intake policy');
select is(
  (select pg_catalog.count(*)
   from pg_catalog.pg_proc as procedure
   join pg_catalog.pg_namespace as namespace on namespace.oid = procedure.pronamespace
   where namespace.nspname='public'
     and procedure.proname in (
       'ensure_placement_payment_requirement','record_payment_receipt',
       'clear_payment_receipt','allocate_payment_receipt_to_placement',
       'record_payment_allocation_reversal','waive_placement_payment_requirement'
     )),
  6::bigint,
  'all six accepted financial mutation RPCs remain present without overloads'
);

-- Authorization and two-tenant financial fixture.
insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
select ('d2c00000-0000-0000-0000-'||pg_catalog.lpad(n::text,12,'0'))::uuid,
  'd2c-user-'||n||'@test.local','x','{}',pg_catalog.now(),pg_catalog.now()
from pg_catalog.generate_series(1,10) as n;

insert into public.organizations(id,name) values
  ('d2c10000-0000-0000-0000-000000000001','D2C Org A'),
  ('d2c10000-0000-0000-0000-000000000002','D2C Org B');

insert into public.profiles(id,normalized_email,active_organization_id,status)
select ('d2c00000-0000-0000-0000-'||pg_catalog.lpad(n::text,12,'0'))::uuid,
  'd2c-user-'||n||'@test.local',
  case when n=10 then 'd2c10000-0000-0000-0000-000000000002'::uuid
    else 'd2c10000-0000-0000-0000-000000000001'::uuid end,
  'active'::public.record_status
from pg_catalog.generate_series(1,10) as n;

insert into public.organization_memberships(id,organization_id,user_id,role,status) values
 ('d2c20000-0000-0000-0000-000000000001','d2c10000-0000-0000-0000-000000000001','d2c00000-0000-0000-0000-000000000001','owner','active'),
 ('d2c20000-0000-0000-0000-000000000002','d2c10000-0000-0000-0000-000000000001','d2c00000-0000-0000-0000-000000000002','administrator','active'),
 ('d2c20000-0000-0000-0000-000000000003','d2c10000-0000-0000-0000-000000000001','d2c00000-0000-0000-0000-000000000003','finance','active'),
 ('d2c20000-0000-0000-0000-000000000004','d2c10000-0000-0000-0000-000000000001','d2c00000-0000-0000-0000-000000000004','sales_manager','active'),
 ('d2c20000-0000-0000-0000-000000000005','d2c10000-0000-0000-0000-000000000001','d2c00000-0000-0000-0000-000000000005','designer','active'),
 ('d2c20000-0000-0000-0000-000000000006','d2c10000-0000-0000-0000-000000000001','d2c00000-0000-0000-0000-000000000006','salesperson','active'),
 ('d2c20000-0000-0000-0000-000000000007','d2c10000-0000-0000-0000-000000000001','d2c00000-0000-0000-0000-000000000007','salesperson','active'),
 ('d2c20000-0000-0000-0000-000000000008','d2c10000-0000-0000-0000-000000000001','d2c00000-0000-0000-0000-000000000008','advertiser','active'),
 ('d2c20000-0000-0000-0000-000000000009','d2c10000-0000-0000-0000-000000000001','d2c00000-0000-0000-0000-000000000009','finance','archived'),
 ('d2c20000-0000-0000-0000-000000000010','d2c10000-0000-0000-0000-000000000002','d2c00000-0000-0000-0000-000000000010','owner','active');

insert into public.advertisers(id,organization_id,name,normalized_name,category,status) values
 ('d2c30000-0000-0000-0000-000000000001','d2c10000-0000-0000-0000-000000000001','Alpha Advertiser','alpha advertiser','Retail','active'),
 ('d2c30000-0000-0000-0000-000000000002','d2c10000-0000-0000-0000-000000000001','Archived Advertiser','archived advertiser','Retail','archived'),
 ('d2c30000-0000-0000-0000-000000000003','d2c10000-0000-0000-0000-000000000002','Foreign Advertiser','foreign advertiser','Retail','active');

insert into public.campaigns(id,organization_id,name,territory,product_type,currency,publication_date,sales_deadline,artwork_deadline,proof_deadline,print_deadline,mailing_quantity,estimated_printing_cost_cents,estimated_postage_cost_cents,configured_slot_count,standard_slot_price_cents,category_exclusivity_enabled,status) values
 ('d2c40000-0000-0000-0000-000000000001','d2c10000-0000-0000-0000-000000000001','Newest Campaign','A','Postcard','USD','2027-06-05','2027-06-01','2027-06-02','2027-06-03','2027-06-04',100,0,0,10,5000,false,'selling'),
 ('d2c40000-0000-0000-0000-000000000002','d2c10000-0000-0000-0000-000000000001','Older Campaign','A','Postcard','USD','2027-05-05','2027-05-01','2027-05-02','2027-05-03','2027-05-04',100,0,0,10,5000,false,'completed'),
 ('d2c40000-0000-0000-0000-000000000003','d2c10000-0000-0000-0000-000000000002','Foreign Campaign','B','Postcard','USD','2027-06-05','2027-06-01','2027-06-02','2027-06-03','2027-06-04',100,0,0,2,5000,false,'selling');

insert into public.campaign_slots(id,organization_id,campaign_id,identifier,side_or_section,status,standard_price_cents,currency) values
 ('d2c50000-0000-0000-0000-000000000001','d2c10000-0000-0000-0000-000000000001','d2c40000-0000-0000-0000-000000000001','A-01','Main','reserved',1000,'USD'),
 ('d2c50000-0000-0000-0000-000000000002','d2c10000-0000-0000-0000-000000000001','d2c40000-0000-0000-0000-000000000001','A-02','Main','reserved',1000,'USD'),
 ('d2c50000-0000-0000-0000-000000000003','d2c10000-0000-0000-0000-000000000001','d2c40000-0000-0000-0000-000000000001','A-03','Main','sold',5000,'USD'),
 ('d2c50000-0000-0000-0000-000000000004','d2c10000-0000-0000-0000-000000000001','d2c40000-0000-0000-0000-000000000001','A-04','Main','reserved',1500,'USD'),
 ('d2c50000-0000-0000-0000-000000000005','d2c10000-0000-0000-0000-000000000001','d2c40000-0000-0000-0000-000000000002','B-01','Main','available',2000,'USD'),
 ('d2c50000-0000-0000-0000-000000000006','d2c10000-0000-0000-0000-000000000001','d2c40000-0000-0000-0000-000000000002','B-02','Main','available',2000,'USD'),
 ('d2c50000-0000-0000-0000-000000000007','d2c10000-0000-0000-0000-000000000002','d2c40000-0000-0000-0000-000000000003','F-01','Main','sold',5000,'USD');

insert into public.opportunities(id,organization_id,advertiser_id,campaign_id,assigned_membership_id,stage) values
 ('d2c60000-0000-0000-0000-000000000001','d2c10000-0000-0000-0000-000000000001','d2c30000-0000-0000-0000-000000000001','d2c40000-0000-0000-0000-000000000001','d2c20000-0000-0000-0000-000000000006','reserved'),
 ('d2c60000-0000-0000-0000-000000000002','d2c10000-0000-0000-0000-000000000001','d2c30000-0000-0000-0000-000000000001','d2c40000-0000-0000-0000-000000000002','d2c20000-0000-0000-0000-000000000006','reserved'),
 ('d2c60000-0000-0000-0000-000000000003','d2c10000-0000-0000-0000-000000000002','d2c30000-0000-0000-0000-000000000003','d2c40000-0000-0000-0000-000000000003','d2c20000-0000-0000-0000-000000000010','reserved');

insert into public.placements(id,organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency,category) values
 ('d2c70000-0000-0000-0000-000000000001','d2c10000-0000-0000-0000-000000000001','d2c40000-0000-0000-0000-000000000001','d2c50000-0000-0000-0000-000000000001','d2c30000-0000-0000-0000-000000000001','d2c60000-0000-0000-0000-000000000001','d2c20000-0000-0000-0000-000000000006','reserved',1000,'USD','Retail'),
 ('d2c70000-0000-0000-0000-000000000002','d2c10000-0000-0000-0000-000000000001','d2c40000-0000-0000-0000-000000000001','d2c50000-0000-0000-0000-000000000002','d2c30000-0000-0000-0000-000000000001','d2c60000-0000-0000-0000-000000000001','d2c20000-0000-0000-0000-000000000006','reserved',1000,'USD','Retail'),
 ('d2c70000-0000-0000-0000-000000000003','d2c10000-0000-0000-0000-000000000001','d2c40000-0000-0000-0000-000000000001','d2c50000-0000-0000-0000-000000000003','d2c30000-0000-0000-0000-000000000001','d2c60000-0000-0000-0000-000000000001','d2c20000-0000-0000-0000-000000000006','confirmed',5000,'USD','Retail'),
 ('d2c70000-0000-0000-0000-000000000004','d2c10000-0000-0000-0000-000000000001','d2c40000-0000-0000-0000-000000000002','d2c50000-0000-0000-0000-000000000005','d2c30000-0000-0000-0000-000000000001','d2c60000-0000-0000-0000-000000000002','d2c20000-0000-0000-0000-000000000006','canceled',2000,'USD','Retail'),
 ('d2c70000-0000-0000-0000-000000000005','d2c10000-0000-0000-0000-000000000001','d2c40000-0000-0000-0000-000000000002','d2c50000-0000-0000-0000-000000000006','d2c30000-0000-0000-0000-000000000001','d2c60000-0000-0000-0000-000000000002','d2c20000-0000-0000-0000-000000000006','completed',2000,'USD','Retail'),
 ('d2c70000-0000-0000-0000-000000000006','d2c10000-0000-0000-0000-000000000001','d2c40000-0000-0000-0000-000000000001','d2c50000-0000-0000-0000-000000000004','d2c30000-0000-0000-0000-000000000001','d2c60000-0000-0000-0000-000000000001','d2c20000-0000-0000-0000-000000000006','reserved',1500,'USD','Retail'),
 ('d2c70000-0000-0000-0000-000000000007','d2c10000-0000-0000-0000-000000000002','d2c40000-0000-0000-0000-000000000003','d2c50000-0000-0000-0000-000000000007','d2c30000-0000-0000-0000-000000000003','d2c60000-0000-0000-0000-000000000003','d2c20000-0000-0000-0000-000000000010','confirmed',5000,'USD','Retail');

insert into public.placement_payment_requirements(id,organization_id,placement_id,advertiser_id,campaign_id,required_amount_cents,currency,requirement_basis,created_by_membership_id) values
 ('d2c80000-0000-0000-0000-000000000002','d2c10000-0000-0000-0000-000000000001','d2c70000-0000-0000-0000-000000000002','d2c30000-0000-0000-0000-000000000001','d2c40000-0000-0000-0000-000000000001',1000,'USD','full_sale_price','d2c20000-0000-0000-0000-000000000001'),
 ('d2c80000-0000-0000-0000-000000000003','d2c10000-0000-0000-0000-000000000001','d2c70000-0000-0000-0000-000000000003','d2c30000-0000-0000-0000-000000000001','d2c40000-0000-0000-0000-000000000001',5000,'USD','full_sale_price','d2c20000-0000-0000-0000-000000000001'),
 ('d2c80000-0000-0000-0000-000000000004','d2c10000-0000-0000-0000-000000000001','d2c70000-0000-0000-0000-000000000004','d2c30000-0000-0000-0000-000000000001','d2c40000-0000-0000-0000-000000000002',2000,'USD','full_sale_price','d2c20000-0000-0000-0000-000000000001'),
 ('d2c80000-0000-0000-0000-000000000006','d2c10000-0000-0000-0000-000000000001','d2c70000-0000-0000-0000-000000000006','d2c30000-0000-0000-0000-000000000001','d2c40000-0000-0000-0000-000000000001',1500,'USD','full_sale_price','d2c20000-0000-0000-0000-000000000001'),
 ('d2c80000-0000-0000-0000-000000000007','d2c10000-0000-0000-0000-000000000002','d2c70000-0000-0000-0000-000000000007','d2c30000-0000-0000-0000-000000000003','d2c40000-0000-0000-0000-000000000003',5000,'USD','full_sale_price','d2c20000-0000-0000-0000-000000000010');

insert into public.payment_receipts(id,organization_id,advertiser_id,gross_amount_cents,currency,received_at,payment_method,recorded_by_membership_id,created_at) values
 ('d2c90000-0000-0000-0000-000000000001','d2c10000-0000-0000-0000-000000000001','d2c30000-0000-0000-0000-000000000001',1000,'USD','2026-01-01 10:00Z','cash','d2c20000-0000-0000-0000-000000000001','2026-01-01 10:01Z'),
 ('d2c90000-0000-0000-0000-000000000002','d2c10000-0000-0000-0000-000000000001','d2c30000-0000-0000-0000-000000000001',10000,'USD','2026-01-02 10:00Z','ach','d2c20000-0000-0000-0000-000000000001','2026-01-02 10:01Z'),
 ('d2c90000-0000-0000-0000-000000000003','d2c10000-0000-0000-0000-000000000001','d2c30000-0000-0000-0000-000000000001',10000,'USD','2026-01-03 10:00Z','check','d2c20000-0000-0000-0000-000000000001','2026-01-03 10:01Z'),
 ('d2c90000-0000-0000-0000-000000000004','d2c10000-0000-0000-0000-000000000001','d2c30000-0000-0000-0000-000000000001',3000,'USD','2026-01-04 10:00Z','card','d2c20000-0000-0000-0000-000000000001','2026-01-04 10:01Z'),
 ('d2c90000-0000-0000-0000-000000000005','d2c10000-0000-0000-0000-000000000001','d2c30000-0000-0000-0000-000000000001',2000,'USD','2026-01-05 10:00Z','money_order','d2c20000-0000-0000-0000-000000000001','2026-01-05 10:01Z'),
 ('d2c90000-0000-0000-0000-000000000006','d2c10000-0000-0000-0000-000000000001','d2c30000-0000-0000-0000-000000000001',1000,'USD','2026-01-06 10:00Z','other','d2c20000-0000-0000-0000-000000000001','2026-01-06 10:01Z'),
 ('d2c90000-0000-0000-0000-000000000007','d2c10000-0000-0000-0000-000000000001','d2c30000-0000-0000-0000-000000000001',2000,'USD','2026-01-07 10:00Z','ach','d2c20000-0000-0000-0000-000000000001','2026-01-07 10:01Z'),
 ('d2c90000-0000-0000-0000-000000000008','d2c10000-0000-0000-0000-000000000002','d2c30000-0000-0000-0000-000000000003',5000,'USD','2026-01-08 10:00Z','ach','d2c20000-0000-0000-0000-000000000010','2026-01-08 10:01Z');

insert into public.payment_receipt_clearances(id,organization_id,receipt_id,cleared_by_membership_id,cleared_at) values
 ('d2ca0000-0000-0000-0000-000000000002','d2c10000-0000-0000-0000-000000000001','d2c90000-0000-0000-0000-000000000002','d2c20000-0000-0000-0000-000000000003','2026-01-02 11:00Z'),
 ('d2ca0000-0000-0000-0000-000000000003','d2c10000-0000-0000-0000-000000000001','d2c90000-0000-0000-0000-000000000003','d2c20000-0000-0000-0000-000000000003','2026-01-03 11:00Z'),
 ('d2ca0000-0000-0000-0000-000000000004','d2c10000-0000-0000-0000-000000000001','d2c90000-0000-0000-0000-000000000004','d2c20000-0000-0000-0000-000000000003','2026-01-04 11:00Z'),
 ('d2ca0000-0000-0000-0000-000000000005','d2c10000-0000-0000-0000-000000000001','d2c90000-0000-0000-0000-000000000005','d2c20000-0000-0000-0000-000000000003','2026-01-05 11:00Z'),
 ('d2ca0000-0000-0000-0000-000000000007','d2c10000-0000-0000-0000-000000000001','d2c90000-0000-0000-0000-000000000007','d2c20000-0000-0000-0000-000000000003','2026-01-07 11:00Z'),
 ('d2ca0000-0000-0000-0000-000000000008','d2c10000-0000-0000-0000-000000000002','d2c90000-0000-0000-0000-000000000008','d2c20000-0000-0000-0000-000000000010','2026-01-08 11:00Z');

insert into public.payment_allocations(id,organization_id,receipt_id,payment_requirement_id,placement_id,advertiser_id,allocated_amount_cents,allocated_by_membership_id,created_at) values
 ('d2cb0000-0000-0000-0000-000000000001','d2c10000-0000-0000-0000-000000000001','d2c90000-0000-0000-0000-000000000003','d2c80000-0000-0000-0000-000000000003','d2c70000-0000-0000-0000-000000000003','d2c30000-0000-0000-0000-000000000001',3000,'d2c20000-0000-0000-0000-000000000003','2026-01-20 10:00Z'),
 ('d2cb0000-0000-0000-0000-000000000002','d2c10000-0000-0000-0000-000000000001','d2c90000-0000-0000-0000-000000000004','d2c80000-0000-0000-0000-000000000003','d2c70000-0000-0000-0000-000000000003','d2c30000-0000-0000-0000-000000000001',3000,'d2c20000-0000-0000-0000-000000000003','2026-01-21 10:00Z'),
 ('d2cb0000-0000-0000-0000-000000000003','d2c10000-0000-0000-0000-000000000001','d2c90000-0000-0000-0000-000000000006','d2c80000-0000-0000-0000-000000000002','d2c70000-0000-0000-0000-000000000002','d2c30000-0000-0000-0000-000000000001',1000,'d2c20000-0000-0000-0000-000000000003','2026-01-22 10:00Z'),
 ('d2cb0000-0000-0000-0000-000000000004','d2c10000-0000-0000-0000-000000000001','d2c90000-0000-0000-0000-000000000007','d2c80000-0000-0000-0000-000000000004','d2c70000-0000-0000-0000-000000000004','d2c30000-0000-0000-0000-000000000001',2000,'d2c20000-0000-0000-0000-000000000003','2026-01-23 10:00Z'),
 ('d2cb0000-0000-0000-0000-000000000008','d2c10000-0000-0000-0000-000000000002','d2c90000-0000-0000-0000-000000000008','d2c80000-0000-0000-0000-000000000007','d2c70000-0000-0000-0000-000000000007','d2c30000-0000-0000-0000-000000000003',5000,'d2c20000-0000-0000-0000-000000000010','2026-01-24 10:00Z');

insert into public.payment_allocation_reversals(id,organization_id,payment_allocation_id,reversal_type,reversal_amount_cents,reason,recorded_by_membership_id,effective_at) values
 ('d2cc0000-0000-0000-0000-000000000001','d2c10000-0000-0000-0000-000000000001','d2cb0000-0000-0000-0000-000000000001','refund',500,'Refund','d2c20000-0000-0000-0000-000000000003','2026-01-10 10:00Z'),
 ('d2cc0000-0000-0000-0000-000000000002','d2c10000-0000-0000-0000-000000000001','d2cb0000-0000-0000-0000-000000000001','dispute',250,'Dispute','d2c20000-0000-0000-0000-000000000003','2026-01-11 10:00Z'),
 ('d2cc0000-0000-0000-0000-000000000003','d2c10000-0000-0000-0000-000000000001','d2cb0000-0000-0000-0000-000000000001','chargeback',250,'Chargeback','d2c20000-0000-0000-0000-000000000003','2026-01-12 10:00Z');

insert into public.placement_payment_waivers(id,organization_id,payment_requirement_id,placement_id,advertiser_id,waiving_membership_id,reason) values
 ('d2cd0000-0000-0000-0000-000000000006','d2c10000-0000-0000-0000-000000000001','d2c80000-0000-0000-0000-000000000006','d2c70000-0000-0000-0000-000000000006','d2c30000-0000-0000-0000-000000000001','d2c20000-0000-0000-0000-000000000001','Approved full waiver');

set local role authenticated;

-- Owner, Administrator, and Finance can use every projection.
select lives_ok(
  format($q$with claim as (select set_config('request.jwt.claim.sub',%L,true),'d2c10000-0000-0000-0000-000000000001'::uuid as org_id) select pg_catalog.count(*) from public.%I((select org_id from claim))$q$,user_id,function_name),
  role_label||' can execute '||function_name
)
from (values
  ('d2c00000-0000-0000-0000-000000000001','Owner'),
  ('d2c00000-0000-0000-0000-000000000002','Administrator'),
  ('d2c00000-0000-0000-0000-000000000003','Finance')
) as allowed(user_id,role_label)
cross join (values
  ('list_placement_financial_statuses'),
  ('list_payment_receipt_summaries'),
  ('list_payment_allocation_summaries'),
  ('list_payment_advertiser_options')
) as functions(function_name);

-- Every other role and trusted-context failure is denied for every projection.
select throws_ok(
  format($q$with claim as (select set_config('request.jwt.claim.sub',%L,true),'d2c10000-0000-0000-0000-000000000001'::uuid as org_id) select pg_catalog.count(*) from public.%I((select org_id from claim))$q$,user_id,function_name),
  '42501','NOT_AUTHORIZED',role_label||' denied '||function_name
)
from (values
  ('d2c00000-0000-0000-0000-000000000004','Sales Manager'),
  ('d2c00000-0000-0000-0000-000000000005','Designer'),
  ('d2c00000-0000-0000-0000-000000000006','assigned Salesperson'),
  ('d2c00000-0000-0000-0000-000000000007','unassigned Salesperson'),
  ('d2c00000-0000-0000-0000-000000000008','Advertiser'),
  ('d2c00000-0000-0000-0000-000000000009','inactive membership'),
  ('d2c00000-0000-0000-0000-000000000010','foreign organization membership')
) as denied(user_id,role_label)
cross join (values
  ('list_placement_financial_statuses'),
  ('list_payment_receipt_summaries'),
  ('list_payment_allocation_summaries'),
  ('list_payment_advertiser_options')
) as functions(function_name);

select throws_ok(
  format($q$with claim as (select set_config('request.jwt.claim.sub','',true),'d2c10000-0000-0000-0000-000000000001'::uuid as org_id) select pg_catalog.count(*) from public.%I((select org_id from claim))$q$,function_name),
  '28000','AUTH_REQUIRED','unauthenticated caller denied '||function_name
)
from (values
  ('list_placement_financial_statuses'),
  ('list_payment_receipt_summaries'),
  ('list_payment_allocation_summaries'),
  ('list_payment_advertiser_options')
) as functions(function_name);

-- Exact placement calculations, inclusion, non-duplication, and ordering.
select set_config('request.jwt.claim.sub','d2c00000-0000-0000-0000-000000000003',true);
select results_eq(
  $$with claim as (select set_config('request.jwt.claim.sub','d2c00000-0000-0000-0000-000000000003',true))
    select placement_id::text from public.list_placement_financial_statuses('d2c10000-0000-0000-0000-000000000001') order by campaign_name,slot_identifier$$,
  array[
    'd2c70000-0000-0000-0000-000000000001',
    'd2c70000-0000-0000-0000-000000000002',
    'd2c70000-0000-0000-0000-000000000003',
    'd2c70000-0000-0000-0000-000000000006',
    'd2c70000-0000-0000-0000-000000000004'
  ]::text[],
  'reserved and confirmed Placements plus canceled financial history are included; irrelevant completed Placement is excluded'
);
select results_eq(
  $$select placement_id::text from public.list_placement_financial_statuses('d2c10000-0000-0000-0000-000000000001')$$,
  array[
    'd2c70000-0000-0000-0000-000000000001',
    'd2c70000-0000-0000-0000-000000000002',
    'd2c70000-0000-0000-0000-000000000003',
    'd2c70000-0000-0000-0000-000000000006',
    'd2c70000-0000-0000-0000-000000000004'
  ]::text[],
  'placement projection has deterministic publication/name/slot/id ordering'
);
select results_eq(
  $$select requirement_present::text||'|'||coalesce(required_amount_cents::text,'null')||'|'||gross_allocated_amount_cents||'|'||cleared_allocated_amount_cents||'|'||reversed_amount_cents||'|'||net_cleared_allocated_amount_cents||'|'||full_waiver_present||'|'||requirement_satisfied||'|'||evidence_conflict_detected from public.list_placement_financial_statuses('d2c10000-0000-0000-0000-000000000001') where placement_id='d2c70000-0000-0000-0000-000000000001'$$,
  array['false|null|0|0|0|0|false|false|false']::text[],
  'active Placement without requirement is safely eligible and has zero evidence totals'
);
select results_eq(
  $$select gross_allocated_amount_cents::text||'|'||cleared_allocated_amount_cents||'|'||reversed_amount_cents||'|'||net_cleared_allocated_amount_cents||'|'||requirement_satisfied from public.list_placement_financial_statuses('d2c10000-0000-0000-0000-000000000001') where placement_id='d2c70000-0000-0000-0000-000000000002'$$,
  array['1000|0|0|0|false']::text[],
  'uncleared allocation contributes gross but no cleared value'
);
select results_eq(
  $$select gross_allocated_amount_cents::text||'|'||cleared_allocated_amount_cents||'|'||reversed_amount_cents||'|'||net_cleared_allocated_amount_cents||'|'||requirement_satisfied from public.list_placement_financial_statuses('d2c10000-0000-0000-0000-000000000001') where placement_id='d2c70000-0000-0000-0000-000000000003'$$,
  array['6000|6000|1000|5000|true']::text[],
  'multiple cleared receipts minus refund, dispute, and chargeback exactly satisfy requirement'
);
select results_eq(
  $$select gross_allocated_amount_cents::text||'|'||cleared_allocated_amount_cents||'|'||full_waiver_present||'|'||requirement_satisfied from public.list_placement_financial_statuses('d2c10000-0000-0000-0000-000000000001') where placement_id='d2c70000-0000-0000-0000-000000000006'$$,
  array['0|0|true|true']::text[],
  'full waiver satisfies requirement without fabricating payment totals'
);
select is((select pg_catalog.count(*) from public.list_placement_financial_statuses('d2c10000-0000-0000-0000-000000000001')),5::bigint,'multiple allocations and reversals create no duplicate placement rows');

-- Receipt availability ignores reversals and remains exact.
select results_eq(
  $$select cleared::text||'|'||coalesce(cleared_at::text,'null')||'|'||total_allocated_amount_cents||'|'||remaining_allocatable_amount_cents||'|'||allocation_count from public.list_payment_receipt_summaries('d2c10000-0000-0000-0000-000000000001') where receipt_id='d2c90000-0000-0000-0000-000000000003'$$,
  array['true|2026-01-03 11:00:00+00|3000|7000|1']::text[],
  'partial receipt allocation is exact and reversals do not reopen receipt availability'
);
select results_eq(
  $$select receipt_id::text||'|'||cleared||'|'||total_allocated_amount_cents||'|'||remaining_allocatable_amount_cents from public.list_payment_receipt_summaries('d2c10000-0000-0000-0000-000000000001') where receipt_id in ('d2c90000-0000-0000-0000-000000000001','d2c90000-0000-0000-0000-000000000002','d2c90000-0000-0000-0000-000000000004') order by receipt_id$$,
  array[
    'd2c90000-0000-0000-0000-000000000001|false|0|1000',
    'd2c90000-0000-0000-0000-000000000002|true|0|10000',
    'd2c90000-0000-0000-0000-000000000004|true|3000|0'
  ]::text[],
  'uncleared, cleared-unallocated, and fully allocated receipts are exact'
);
select results_eq(
  $$select receipt_id::text from public.list_payment_receipt_summaries('d2c10000-0000-0000-0000-000000000001')$$,
  array[
    'd2c90000-0000-0000-0000-000000000007','d2c90000-0000-0000-0000-000000000006',
    'd2c90000-0000-0000-0000-000000000005','d2c90000-0000-0000-0000-000000000004',
    'd2c90000-0000-0000-0000-000000000003','d2c90000-0000-0000-0000-000000000002',
    'd2c90000-0000-0000-0000-000000000001'
  ]::text[],
  'receipt projection has deterministic received/created/id ordering and no duplicates'
);

-- Allocation reversibility is exact, includes canceled history, and never goes negative.
select results_eq(
  $$select receipt_cleared::text||'|'||reversed_amount_cents||'|'||remaining_reversible_amount_cents||'|'||reversal_count from public.list_payment_allocation_summaries('d2c10000-0000-0000-0000-000000000001') where payment_allocation_id='d2cb0000-0000-0000-0000-000000000001'$$,
  array['true|1000|2000|3']::text[],
  'partial multiple-type reversals have exact remaining reversible amount and count'
);
select results_eq(
  $$select receipt_cleared::text||'|'||reversed_amount_cents||'|'||remaining_reversible_amount_cents from public.list_payment_allocation_summaries('d2c10000-0000-0000-0000-000000000001') where payment_allocation_id='d2cb0000-0000-0000-0000-000000000003'$$,
  array['false|0|1000']::text[],
  'uncleared allocation is displayed but not described as cleared'
);
select is((select pg_catalog.count(*) from public.list_payment_allocation_summaries('d2c10000-0000-0000-0000-000000000001') where placement_id='d2c70000-0000-0000-0000-000000000004'),1::bigint,'canceled Placement allocation remains visible');
select ok(not exists(select 1 from public.list_payment_allocation_summaries('d2c10000-0000-0000-0000-000000000001') where remaining_reversible_amount_cents < 0),'allocation projection never emits a negative remainder');
select results_eq(
  $$select payment_allocation_id::text from public.list_payment_allocation_summaries('d2c10000-0000-0000-0000-000000000001')$$,
  array[
    'd2cb0000-0000-0000-0000-000000000004','d2cb0000-0000-0000-0000-000000000003',
    'd2cb0000-0000-0000-0000-000000000002','d2cb0000-0000-0000-0000-000000000001'
  ]::text[],
  'allocation projection has deterministic created/id ordering and no duplicates'
);

-- Add cleared overpayment and prove satisfaction remains true with exact totals.
reset role;
insert into public.payment_allocations(id,organization_id,receipt_id,payment_requirement_id,placement_id,advertiser_id,allocated_amount_cents,allocated_by_membership_id,created_at) values
 ('d2cb0000-0000-0000-0000-000000000005','d2c10000-0000-0000-0000-000000000001','d2c90000-0000-0000-0000-000000000005','d2c80000-0000-0000-0000-000000000003','d2c70000-0000-0000-0000-000000000003','d2c30000-0000-0000-0000-000000000001',2000,'d2c20000-0000-0000-0000-000000000003','2026-01-25 10:00Z');
set local role authenticated;
select set_config('request.jwt.claim.sub','d2c00000-0000-0000-0000-000000000003',true);
select results_eq(
  $$select gross_allocated_amount_cents::text||'|'||cleared_allocated_amount_cents||'|'||reversed_amount_cents||'|'||net_cleared_allocated_amount_cents||'|'||requirement_satisfied from public.list_placement_financial_statuses('d2c10000-0000-0000-0000-000000000001') where placement_id='d2c70000-0000-0000-0000-000000000003'$$,
  array['8000|8000|1000|7000|true']::text[],
  'cleared overpayment remains satisfied with exact totals'
);

-- Tenant isolation: foreign evidence is available only in its exact trusted context.
select throws_ok(
  $$with claim as (select set_config('request.jwt.claim.sub','d2c00000-0000-0000-0000-000000000001',true) as configured) select * from public.list_payment_receipt_summaries((select 'd2c10000-0000-0000-0000-000000000002'::uuid from claim))$$,
  '42501','NOT_AUTHORIZED','Org A owner cannot supply Org B trusted ID'
);
select results_eq(
  $$with claim as (select set_config('request.jwt.claim.sub','d2c00000-0000-0000-0000-000000000010',true) as configured) select advertiser_name from public.list_payment_advertiser_options((select 'd2c10000-0000-0000-0000-000000000002'::uuid from claim))$$,
  array['Foreign Advertiser']::text[],
  'Org B context returns only Org B advertiser option'
);
select results_eq(
  $$select placement_id::text from public.list_placement_financial_statuses('d2c10000-0000-0000-0000-000000000002')$$,
  array['d2c70000-0000-0000-0000-000000000007']::text[],
  'Org B placement projection contains no Org A Placement'
);
select results_eq(
  $$select receipt_id::text from public.list_payment_receipt_summaries('d2c10000-0000-0000-0000-000000000002')$$,
  array['d2c90000-0000-0000-0000-000000000008']::text[],
  'Org B receipt projection contains no Org A receipt'
);
select results_eq(
  $$select payment_allocation_id::text from public.list_payment_allocation_summaries('d2c10000-0000-0000-0000-000000000002')$$,
  array['d2cb0000-0000-0000-0000-000000000008']::text[],
  'Org B allocation projection contains no Org A allocation'
);

-- The options projection returns exact active same-tenant IDs/names only.
select set_config('request.jwt.claim.sub','d2c00000-0000-0000-0000-000000000003',true);
select results_eq(
  $$select advertiser_id::text||'|'||advertiser_name from public.list_payment_advertiser_options('d2c10000-0000-0000-0000-000000000001')$$,
  array['d2c30000-0000-0000-0000-000000000001|Alpha Advertiser']::text[],
  'advertiser options exclude archived and foreign advertisers'
);

-- Declared and serialized result rows contain no sensitive fields.
select ok(
  not exists (
    select 1
    from pg_catalog.pg_proc as procedure,
      unnest(procedure.proargnames, procedure.proargmodes) as argument(argument_name,argument_mode)
    where procedure.oid = function_signature::regprocedure
      and argument.argument_mode in ('o','t')
      and argument.argument_name ~ '(operation|reference|reason|membership|actor_user|audit|storage|path|metadata)'
  ),
  function_signature||' declares no sensitive result field'
)
from (values
  ('public.list_placement_financial_statuses(uuid)'),
  ('public.list_payment_receipt_summaries(uuid)'),
  ('public.list_payment_allocation_summaries(uuid)'),
  ('public.list_payment_advertiser_options(uuid)')
) as functions(function_signature);
select ok(
  (select pg_catalog.row_to_json(summary)::text
   from public.list_payment_receipt_summaries('d2c10000-0000-0000-0000-000000000001') as summary
   limit 1) !~ '(operation_id|reference|membership_id|audit|storage_path|metadata)',
  'serialized receipt summary excludes sensitive and arbitrary fields'
);
select ok(
  (select pg_catalog.row_to_json(summary)::text
   from public.list_payment_allocation_summaries('d2c10000-0000-0000-0000-000000000001') as summary
   limit 1) !~ '(operation_id|reference|reason|membership_id|audit|storage_path|metadata)',
  'serialized allocation summary excludes sensitive and arbitrary fields'
);

-- Ambiguous membership context fails closed even if a privileged corruption
-- temporarily bypasses the catalog uniqueness constraint.
reset role;
savepoint duplicate_membership_context;
alter table public.organization_memberships
  drop constraint organization_memberships_organization_id_user_id_key;
-- The deliberate catalog mutation invalidates cached SECURITY DEFINER plans on PostgreSQL 17.
discard plans;
insert into public.organization_memberships(id,organization_id,user_id,role,status) values
 ('d2c20000-0000-0000-0000-000000000099','d2c10000-0000-0000-0000-000000000001','d2c00000-0000-0000-0000-000000000001','owner','active');
set local role authenticated;
select throws_ok(
  $$with claim as (select set_config('request.jwt.claim.sub','d2c00000-0000-0000-0000-000000000001',true) as configured) select * from public.list_placement_financial_statuses((select 'd2c10000-0000-0000-0000-000000000001'::uuid from claim))$$,
  '42501','NOT_AUTHORIZED','duplicate active membership context fails closed'
);
reset role;
rollback to savepoint duplicate_membership_context;

-- Privileged, rolled-back corruption cannot produce false status or negative values.
savepoint stale_requirement_corruption;
update public.placements set sale_price_cents = 5001
where id='d2c70000-0000-0000-0000-000000000003';
set local role authenticated;
select set_config('request.jwt.claim.sub','d2c00000-0000-0000-0000-000000000003',true);
select results_eq(
  $$select requirement_satisfied::text||'|'||evidence_conflict_detected from public.list_placement_financial_statuses('d2c10000-0000-0000-0000-000000000001') where placement_id='d2c70000-0000-0000-0000-000000000003'$$,
  array['false|true']::text[],
  'stale requirement/Placement mismatch is marked conflicting and never satisfied'
);
reset role;
rollback to savepoint stale_requirement_corruption;

savepoint malformed_clearance_corruption;
alter table public.payment_receipt_clearances disable trigger payment_receipt_clearances_reject_mutation;
update public.payment_receipt_clearances set cleared_at='2025-01-01'
where receipt_id='d2c90000-0000-0000-0000-000000000003';
set local role authenticated;
select set_config('request.jwt.claim.sub','d2c00000-0000-0000-0000-000000000003',true);
select throws_ok(
  $$select * from public.list_payment_receipt_summaries('d2c10000-0000-0000-0000-000000000001')$$,
  '55000','FINANCIAL_READ_EVIDENCE_CONFLICT','malformed clearance makes receipt projection fail closed'
);
select throws_ok(
  $$select * from public.list_payment_allocation_summaries('d2c10000-0000-0000-0000-000000000001')$$,
  '55000','FINANCIAL_READ_EVIDENCE_CONFLICT','malformed clearance makes allocation projection fail closed'
);
reset role;
rollback to savepoint malformed_clearance_corruption;

-- Every fixed-size projection rejects 2,001 candidates without truncation.
savepoint advertiser_result_limit;
insert into public.advertisers(organization_id,name,normalized_name,category)
select 'd2c10000-0000-0000-0000-000000000001',
  'Limit Advertiser '||n,'limit advertiser '||n,'Test'
from pg_catalog.generate_series(1,2000) as n;
set local role authenticated;
select set_config('request.jwt.claim.sub','d2c00000-0000-0000-0000-000000000003',true);
select throws_ok($$select * from public.list_payment_advertiser_options('d2c10000-0000-0000-0000-000000000001')$$,'54000','FINANCIAL_READ_RESULT_LIMIT_EXCEEDED','advertiser options reject more than 2,000 rows');
reset role;
rollback to savepoint advertiser_result_limit;

savepoint receipt_result_limit;
insert into public.payment_receipts(organization_id,advertiser_id,gross_amount_cents,currency,received_at,payment_method,recorded_by_membership_id)
select 'd2c10000-0000-0000-0000-000000000001','d2c30000-0000-0000-0000-000000000001',1,'USD','2026-02-01','cash','d2c20000-0000-0000-0000-000000000003'
from pg_catalog.generate_series(1,1994);
set local role authenticated;
select set_config('request.jwt.claim.sub','d2c00000-0000-0000-0000-000000000003',true);
select throws_ok($$select * from public.list_payment_receipt_summaries('d2c10000-0000-0000-0000-000000000001')$$,'54000','FINANCIAL_READ_RESULT_LIMIT_EXCEEDED','receipt summaries reject more than 2,000 rows');
reset role;
rollback to savepoint receipt_result_limit;

savepoint allocation_result_limit;
insert into public.payment_allocations(organization_id,receipt_id,payment_requirement_id,placement_id,advertiser_id,allocated_amount_cents,allocated_by_membership_id)
select 'd2c10000-0000-0000-0000-000000000001','d2c90000-0000-0000-0000-000000000002','d2c80000-0000-0000-0000-000000000003','d2c70000-0000-0000-0000-000000000003','d2c30000-0000-0000-0000-000000000001',1,'d2c20000-0000-0000-0000-000000000003'
from pg_catalog.generate_series(1,1997);
set local role authenticated;
select set_config('request.jwt.claim.sub','d2c00000-0000-0000-0000-000000000003',true);
select throws_ok($$select * from public.list_payment_allocation_summaries('d2c10000-0000-0000-0000-000000000001')$$,'54000','FINANCIAL_READ_RESULT_LIMIT_EXCEEDED','allocation summaries reject more than 2,000 rows');
reset role;
rollback to savepoint allocation_result_limit;

savepoint placement_result_limit;
insert into public.campaign_slots(id,organization_id,campaign_id,identifier,side_or_section,status,standard_price_cents,currency)
select ('d2ce0000-0000-0000-'||pg_catalog.lpad(n::text,4,'0')||'-000000000000')::uuid,
  'd2c10000-0000-0000-0000-000000000001','d2c40000-0000-0000-0000-000000000001','Limit Slot '||n,'Limit','reserved',1,'USD'
from pg_catalog.generate_series(1,1996) as n;
insert into public.placements(id,organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency,category)
select ('d2cf0000-0000-0000-'||pg_catalog.lpad(n::text,4,'0')||'-000000000000')::uuid,
  'd2c10000-0000-0000-0000-000000000001','d2c40000-0000-0000-0000-000000000001',
  ('d2ce0000-0000-0000-'||pg_catalog.lpad(n::text,4,'0')||'-000000000000')::uuid,
  'd2c30000-0000-0000-0000-000000000001','d2c60000-0000-0000-0000-000000000001','d2c20000-0000-0000-0000-000000000006','reserved',1,'USD','Retail'
from pg_catalog.generate_series(1,1996) as n;
set local role authenticated;
select set_config('request.jwt.claim.sub','d2c00000-0000-0000-0000-000000000003',true);
select throws_ok($$select * from public.list_placement_financial_statuses('d2c10000-0000-0000-0000-000000000001')$$,'54000','FINANCIAL_READ_RESULT_LIMIT_EXCEEDED','placement statuses reject more than 2,000 rows');
reset role;
rollback to savepoint placement_result_limit;

-- The outer transaction is the cleanup mechanism; all fixtures are still scoped.
select is((select pg_catalog.count(*) from public.payment_receipts where organization_id in ('d2c10000-0000-0000-0000-000000000001','d2c10000-0000-0000-0000-000000000002')),8::bigint,'result-limit receipt fixtures leave zero residue before outer rollback');
select is((select pg_catalog.count(*) from public.payment_allocations where organization_id in ('d2c10000-0000-0000-0000-000000000001','d2c10000-0000-0000-0000-000000000002')),6::bigint,'result-limit allocation fixtures leave zero residue before outer rollback');

select * from finish();
rollback;

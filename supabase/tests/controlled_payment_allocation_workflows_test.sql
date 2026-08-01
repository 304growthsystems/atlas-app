begin;
create extension if not exists pgtap;
select no_plan();

-- Additive catalog contract.
select has_column('public','payment_allocations','operation_id','allocation operation ID exists');
select has_column('public','payment_allocation_reversals','operation_id','reversal operation ID exists');
select has_column('public','placement_payment_waivers','operation_id','waiver operation ID exists');
select col_type_is('public','payment_allocations','operation_id','uuid','allocation operation ID is uuid');
select col_type_is('public','payment_allocation_reversals','operation_id','uuid','reversal operation ID is uuid');
select col_type_is('public','placement_payment_waivers','operation_id','uuid','waiver operation ID is uuid');
select col_is_null('public','payment_allocations','operation_id','legacy allocations may omit operation ID');
select col_is_null('public','payment_allocation_reversals','operation_id','legacy reversals may omit operation ID');
select col_is_null('public','placement_payment_waivers','operation_id','legacy waivers may omit operation ID');
select has_index('public','payment_allocations','payment_allocations_org_operation_key','allocation operation index exists');
select has_index('public','payment_allocation_reversals','payment_allocation_reversals_org_operation_key','reversal operation index exists');
select has_index('public','placement_payment_waivers','placement_payment_waivers_org_operation_key','waiver operation index exists');
select is((select count(*) from pg_catalog.pg_indexes where schemaname='public' and indexname in ('payment_allocations_org_operation_key','payment_allocation_reversals_org_operation_key','placement_payment_waivers_org_operation_key') and indexdef like '%UNIQUE INDEX%' and indexdef like '%organization_id, operation_id%' and indexdef like '%WHERE (operation_id IS NOT NULL)%'),3::bigint,'all operation indexes are tenant-scoped partial unique indexes');

select has_function('public','allocate_payment_receipt_to_placement',array['uuid','uuid','uuid','uuid','bigint'],'allocation RPC signature exists');
select has_function('public','record_payment_allocation_reversal',array['uuid','uuid','uuid','text','bigint','timestamp with time zone','text'],'reversal RPC signature exists');
select has_function('public','waive_placement_payment_requirement',array['uuid','uuid','uuid','text'],'waiver RPC signature exists');
select is_definer('public','allocate_payment_receipt_to_placement',array['uuid','uuid','uuid','uuid','bigint'],'allocation RPC is security definer');
select is_definer('public','record_payment_allocation_reversal',array['uuid','uuid','uuid','text','bigint','timestamp with time zone','text'],'reversal RPC is security definer');
select is_definer('public','waive_placement_payment_requirement',array['uuid','uuid','uuid','text'],'waiver RPC is security definer');
select is((select count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname in ('allocate_payment_receipt_to_placement','record_payment_allocation_reversal','waive_placement_payment_requirement') and pg_catalog.pg_get_userbyid(p.proowner)='postgres'),3::bigint,'all RPCs are postgres-owned');
select is((select count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname in ('allocate_payment_receipt_to_placement','record_payment_allocation_reversal','waive_placement_payment_requirement') and p.proconfig=array['search_path=""']::text[]),3::bigint,'all RPCs have empty search paths');
select is((select count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname in ('allocate_payment_receipt_to_placement','record_payment_allocation_reversal','waive_placement_payment_requirement')),3::bigint,'RPCs have no overloads');
select is(pg_catalog.pg_get_function_result('public.allocate_payment_receipt_to_placement(uuid,uuid,uuid,uuid,bigint)'::regprocedure),'TABLE(payment_allocation_id uuid, receipt_id uuid, payment_requirement_id uuid, placement_id uuid, allocated_amount_cents bigint, currency text, receipt_cleared boolean, replayed boolean)','allocation result is exact');
select is(pg_catalog.pg_get_function_result('public.record_payment_allocation_reversal(uuid,uuid,uuid,text,bigint,timestamp with time zone,text)'::regprocedure),'TABLE(reversal_id uuid, payment_allocation_id uuid, reversal_type text, reversal_amount_cents bigint, currency text, effective_at timestamp with time zone, replayed boolean)','reversal result is exact');
select is(pg_catalog.pg_get_function_result('public.waive_placement_payment_requirement(uuid,uuid,uuid,text)'::regprocedure),'TABLE(waiver_id uuid, payment_requirement_id uuid, placement_id uuid, required_amount_cents bigint, currency text, replayed boolean)','waiver result is exact');

select function_privs_are('public','allocate_payment_receipt_to_placement',array['uuid','uuid','uuid','uuid','bigint'],'authenticated',array['EXECUTE'],'authenticated alone executes allocation');
select function_privs_are('public','record_payment_allocation_reversal',array['uuid','uuid','uuid','text','bigint','timestamp with time zone','text'],'authenticated',array['EXECUTE'],'authenticated alone executes reversal');
select function_privs_are('public','waive_placement_payment_requirement',array['uuid','uuid','uuid','text'],'authenticated',array['EXECUTE'],'authenticated alone executes waiver');
select ok(not has_function_privilege('public','public.allocate_payment_receipt_to_placement(uuid,uuid,uuid,uuid,bigint)','EXECUTE'),'PUBLIC cannot allocate');
select ok(not has_function_privilege('anon','public.allocate_payment_receipt_to_placement(uuid,uuid,uuid,uuid,bigint)','EXECUTE'),'anon cannot allocate');
select ok(not has_function_privilege('service_role','public.allocate_payment_receipt_to_placement(uuid,uuid,uuid,uuid,bigint)','EXECUTE'),'service role cannot allocate');
select ok(not has_function_privilege('service_role','public.record_payment_allocation_reversal(uuid,uuid,uuid,text,bigint,timestamp with time zone,text)','EXECUTE'),'service role cannot reverse');
select ok(not has_function_privilege('service_role','public.waive_placement_payment_requirement(uuid,uuid,uuid,text)','EXECUTE'),'service role cannot waive');
select policies_are('public','payment_allocations',array[]::text[],'allocation RLS has zero policies');
select policies_are('public','payment_allocation_reversals',array[]::text[],'reversal RLS has zero policies');
select policies_are('public','placement_payment_waivers',array[]::text[],'waiver RLS has zero policies');
select policies_are('storage','objects',array['artwork_asset_intakes_exact_insert'],'Storage policy inventory is unchanged');
select table_privs_are('public','payment_allocations','authenticated',array[]::text[],'authenticated has no allocation table privileges');
select table_privs_are('public','payment_allocation_reversals','authenticated',array[]::text[],'authenticated has no reversal table privileges');
select table_privs_are('public','placement_payment_waivers','authenticated',array[]::text[],'authenticated has no waiver table privileges');
select table_privs_are('public','payment_allocations','service_role',array[]::text[],'service role has no allocation privileges');
select table_privs_are('public','payment_allocation_reversals','service_role',array[]::text[],'service role has no reversal privileges');
select table_privs_are('public','placement_payment_waivers','service_role',array[]::text[],'service role has no waiver privileges');
select trigger_is('public','payment_allocations','payment_allocations_validate','public','validate_payment_allocation','allocation ceiling trigger remains');
select trigger_is('public','payment_allocation_reversals','payment_allocation_reversals_validate','public','validate_payment_allocation_reversal','reversal ceiling trigger remains');
select trigger_is('public','payment_allocations','payment_allocations_reject_mutation','public','reject_financial_evidence_mutation','allocation immutability remains');
select trigger_is('public','payment_allocation_reversals','payment_allocation_reversals_reject_mutation','public','reject_financial_evidence_mutation','reversal immutability remains');
select trigger_is('public','placement_payment_waivers','placement_payment_waivers_reject_mutation','public','reject_financial_evidence_mutation','waiver immutability remains');

-- Complete actor and financial fixture.
insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
select ('d2b00000-0000-0000-0000-'||pg_catalog.lpad(n::text,12,'0'))::uuid,'d2b-user-'||n||'@test.local','x','{}',now(),now()
from pg_catalog.generate_series(1,11) n;
insert into public.organizations(id,name) values ('d2b01000-0000-0000-0000-000000000001','D2B Org A'),('d2b01000-0000-0000-0000-000000000002','D2B Org B');
insert into public.profiles(id,normalized_email,active_organization_id,status)
select ('d2b00000-0000-0000-0000-'||pg_catalog.lpad(n::text,12,'0'))::uuid,'d2b-user-'||n||'@test.local',case when n=11 then 'd2b01000-0000-0000-0000-000000000002'::uuid else 'd2b01000-0000-0000-0000-000000000001'::uuid end,'active'::public.record_status from pg_catalog.generate_series(1,11) n;
insert into public.organization_memberships(id,organization_id,user_id,role,status) values
 ('d2b02000-0000-0000-0000-000000000001','d2b01000-0000-0000-0000-000000000001','d2b00000-0000-0000-0000-000000000001','owner','active'),
 ('d2b02000-0000-0000-0000-000000000002','d2b01000-0000-0000-0000-000000000001','d2b00000-0000-0000-0000-000000000002','administrator','active'),
 ('d2b02000-0000-0000-0000-000000000003','d2b01000-0000-0000-0000-000000000001','d2b00000-0000-0000-0000-000000000003','finance','active'),
 ('d2b02000-0000-0000-0000-000000000004','d2b01000-0000-0000-0000-000000000001','d2b00000-0000-0000-0000-000000000004','sales_manager','active'),
 ('d2b02000-0000-0000-0000-000000000005','d2b01000-0000-0000-0000-000000000001','d2b00000-0000-0000-0000-000000000005','designer','active'),
 ('d2b02000-0000-0000-0000-000000000006','d2b01000-0000-0000-0000-000000000001','d2b00000-0000-0000-0000-000000000006','salesperson','active'),
 ('d2b02000-0000-0000-0000-000000000007','d2b01000-0000-0000-0000-000000000001','d2b00000-0000-0000-0000-000000000007','salesperson','active'),
 ('d2b02000-0000-0000-0000-000000000008','d2b01000-0000-0000-0000-000000000001','d2b00000-0000-0000-0000-000000000008','advertiser','active'),
 ('d2b02000-0000-0000-0000-000000000009','d2b01000-0000-0000-0000-000000000001','d2b00000-0000-0000-0000-000000000009','finance','archived'),
 ('d2b02000-0000-0000-0000-000000000011','d2b01000-0000-0000-0000-000000000002','d2b00000-0000-0000-0000-000000000011','owner','active');
insert into public.advertisers(id,organization_id,name,normalized_name,category) values
 ('d2b04000-0000-0000-0000-000000000001','d2b01000-0000-0000-0000-000000000001','Advertiser A','advertiser a','Retail'),
 ('d2b04000-0000-0000-0000-000000000002','d2b01000-0000-0000-0000-000000000001','Advertiser B','advertiser b','Food'),
 ('d2b04000-0000-0000-0000-000000000003','d2b01000-0000-0000-0000-000000000002','Foreign','foreign','Retail');
insert into public.campaigns(id,organization_id,name,territory,product_type,currency,publication_date,sales_deadline,artwork_deadline,proof_deadline,print_deadline,mailing_quantity,estimated_printing_cost_cents,estimated_postage_cost_cents,configured_slot_count,standard_slot_price_cents,category_exclusivity_enabled,status) values
 ('d2b05000-0000-0000-0000-000000000001','d2b01000-0000-0000-0000-000000000001','Campaign','A','Postcard','USD','2028-05-05','2028-05-01','2028-05-02','2028-05-03','2028-05-04',100,0,0,12,25000,false,'selling');
insert into public.campaign_slots(id,organization_id,campaign_id,identifier,side_or_section,status,standard_price_cents,currency)
select ('d2b06000-0000-0000-0000-'||pg_catalog.lpad(n::text,12,'0'))::uuid,'d2b01000-0000-0000-0000-000000000001','d2b05000-0000-0000-0000-000000000001','Slot '||n,'Section','reserved',25000,'USD' from pg_catalog.generate_series(1,12) n;
insert into public.opportunities(id,organization_id,advertiser_id,campaign_id,assigned_membership_id,stage) values
 ('d2b07000-0000-0000-0000-000000000001','d2b01000-0000-0000-0000-000000000001','d2b04000-0000-0000-0000-000000000001','d2b05000-0000-0000-0000-000000000001','d2b02000-0000-0000-0000-000000000006','reserved'),
 ('d2b07000-0000-0000-0000-000000000002','d2b01000-0000-0000-0000-000000000001','d2b04000-0000-0000-0000-000000000002','d2b05000-0000-0000-0000-000000000001','d2b02000-0000-0000-0000-000000000006','reserved');
insert into public.placements(id,organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency,category)
select ('d2b08000-0000-0000-0000-'||pg_catalog.lpad(n::text,12,'0'))::uuid,'d2b01000-0000-0000-0000-000000000001','d2b05000-0000-0000-0000-000000000001',('d2b06000-0000-0000-0000-'||pg_catalog.lpad(n::text,12,'0'))::uuid,case when n=5 then 'd2b04000-0000-0000-0000-000000000002'::uuid else 'd2b04000-0000-0000-0000-000000000001'::uuid end,case when n=5 then 'd2b07000-0000-0000-0000-000000000002'::uuid else 'd2b07000-0000-0000-0000-000000000001'::uuid end,'d2b02000-0000-0000-0000-000000000006',case when n=3 then 'canceled'::public.placement_status when n=4 then 'held'::public.placement_status when n=2 then 'confirmed'::public.placement_status else 'reserved'::public.placement_status end,case when n=2 then 26000 else 25000 end,'USD','Retail' from pg_catalog.generate_series(1,12) n;
insert into public.placement_payment_requirements(id,organization_id,placement_id,advertiser_id,campaign_id,required_amount_cents,currency,requirement_basis,created_by_membership_id)
select ('d2b09000-0000-0000-0000-'||pg_catalog.lpad(n::text,12,'0'))::uuid,'d2b01000-0000-0000-0000-000000000001',('d2b08000-0000-0000-0000-'||pg_catalog.lpad(n::text,12,'0'))::uuid,case when n=5 then 'd2b04000-0000-0000-0000-000000000002'::uuid else 'd2b04000-0000-0000-0000-000000000001'::uuid end,'d2b05000-0000-0000-0000-000000000001',case when n=2 then 26000 else 25000 end,'USD','full_sale_price','d2b02000-0000-0000-0000-000000000001' from pg_catalog.generate_series(1,11) n;
insert into public.payment_receipts(id,organization_id,advertiser_id,gross_amount_cents,currency,received_at,payment_method,reference,recorded_by_membership_id) values
 ('d2b0a000-0000-0000-0000-000000000001','d2b01000-0000-0000-0000-000000000001','d2b04000-0000-0000-0000-000000000001',100000,'USD','2026-01-01','ach',null,'d2b02000-0000-0000-0000-000000000001'),
 ('d2b0a000-0000-0000-0000-000000000002','d2b01000-0000-0000-0000-000000000001','d2b04000-0000-0000-0000-000000000001',100000,'USD','2026-01-01','check','R2','d2b02000-0000-0000-0000-000000000001'),
 ('d2b0a000-0000-0000-0000-000000000003','d2b01000-0000-0000-0000-000000000001','d2b04000-0000-0000-0000-000000000001',100000,'USD','2026-01-01','cash',null,'d2b02000-0000-0000-0000-000000000001'),
 ('d2b0a000-0000-0000-0000-000000000004','d2b01000-0000-0000-0000-000000000001','d2b04000-0000-0000-0000-000000000002',100000,'USD','2026-01-01','ach',null,'d2b02000-0000-0000-0000-000000000001'),
 ('d2b0a000-0000-0000-0000-000000000005','d2b01000-0000-0000-0000-000000000001','d2b04000-0000-0000-0000-000000000001',100000,'EUR','2026-01-01','ach',null,'d2b02000-0000-0000-0000-000000000001'),
 ('d2b0a000-0000-0000-0000-000000000006','d2b01000-0000-0000-0000-000000000001','d2b04000-0000-0000-0000-000000000001',100000,'USD',now()+interval '1 hour','ach',null,'d2b02000-0000-0000-0000-000000000001'),
 ('d2b0a000-0000-0000-0000-000000000007','d2b01000-0000-0000-0000-000000000001','d2b04000-0000-0000-0000-000000000001',100000,'USD','2026-01-01','ach',null,'d2b02000-0000-0000-0000-000000000001'),
 ('d2b0a000-0000-0000-0000-000000000008','d2b01000-0000-0000-0000-000000000001','d2b04000-0000-0000-0000-000000000001',10000,'USD','2026-01-01','ach',null,'d2b02000-0000-0000-0000-000000000001'),
 ('d2b0a000-0000-0000-0000-000000000009','d2b01000-0000-0000-0000-000000000001','d2b04000-0000-0000-0000-000000000001',9000,'USD','2026-01-01','ach',null,'d2b02000-0000-0000-0000-000000000001');
insert into public.payment_receipt_clearances(id,organization_id,receipt_id,cleared_by_membership_id,cleared_at,clearance_reference) values
 ('d2b0b000-0000-0000-0000-000000000002','d2b01000-0000-0000-0000-000000000001','d2b0a000-0000-0000-0000-000000000002','d2b02000-0000-0000-0000-000000000001','2026-01-02','settled'),
 ('d2b0b000-0000-0000-0000-000000000003','d2b01000-0000-0000-0000-000000000001','d2b0a000-0000-0000-0000-000000000003','d2b02000-0000-0000-0000-000000000001','2026-01-02','settled'),
 ('d2b0b000-0000-0000-0000-000000000007','d2b01000-0000-0000-0000-000000000001','d2b0a000-0000-0000-0000-000000000007','d2b02000-0000-0000-0000-000000000001','2026-01-02','settled'),
 ('d2b0b000-0000-0000-0000-000000000009','d2b01000-0000-0000-0000-000000000001','d2b0a000-0000-0000-0000-000000000009','d2b02000-0000-0000-0000-000000000001','2026-01-02','settled');

-- Unauthenticated calls are rejected.
select throws_ok($$select * from public.allocate_payment_receipt_to_placement('d2b01000-0000-0000-0000-000000000001','d2b0c000-0000-0000-0000-000000000001','d2b0a000-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000001',1)$$,'28000','AUTH_REQUIRED','allocation requires auth');
select throws_ok($$select * from public.record_payment_allocation_reversal('d2b01000-0000-0000-0000-000000000001','d2b0d000-0000-0000-0000-000000000001',gen_random_uuid(),'refund',1,'2026-01-03','reason')$$,'28000','AUTH_REQUIRED','reversal requires auth');
select throws_ok($$select * from public.waive_placement_payment_requirement('d2b01000-0000-0000-0000-000000000001','d2b0e000-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000006','reason')$$,'28000','AUTH_REQUIRED','waiver requires auth');

set local role authenticated;
-- Allocation authorization matrix: owner/admin/finance succeed; all others fail.
select lives_ok(format($q$with c as (select set_config('request.jwt.claim.sub',%L,true)) select * from public.allocate_payment_receipt_to_placement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),%L,'d2b0a000-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000002',1)$q$,uid,op),label) from (values
 ('d2b00000-0000-0000-0000-000000000001','d2b0c100-0000-0000-0000-000000000001','Owner allocates'),
 ('d2b00000-0000-0000-0000-000000000002','d2b0c100-0000-0000-0000-000000000002','Administrator allocates'),
 ('d2b00000-0000-0000-0000-000000000003','d2b0c100-0000-0000-0000-000000000003','Finance allocates')) a(uid,op,label);
select throws_ok(format($q$with c as (select set_config('request.jwt.claim.sub',%L,true)) select * from public.allocate_payment_receipt_to_placement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),%L,'d2b0a000-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000002',1)$q$,uid,op),'42501','NOT_AUTHORIZED',label) from (values
 ('d2b00000-0000-0000-0000-000000000004','d2b0c200-0000-0000-0000-000000000004','Sales Manager denied'),
 ('d2b00000-0000-0000-0000-000000000005','d2b0c200-0000-0000-0000-000000000005','Designer denied'),
 ('d2b00000-0000-0000-0000-000000000006','d2b0c200-0000-0000-0000-000000000006','assigned Salesperson denied'),
 ('d2b00000-0000-0000-0000-000000000007','d2b0c200-0000-0000-0000-000000000007','unassigned Salesperson denied'),
 ('d2b00000-0000-0000-0000-000000000008','d2b0c200-0000-0000-0000-000000000008','Advertiser denied'),
 ('d2b00000-0000-0000-0000-000000000009','d2b0c200-0000-0000-0000-000000000009','inactive denied'),
 ('d2b00000-0000-0000-0000-000000000011','d2b0c200-0000-0000-0000-000000000011','foreign denied')) a(uid,op,label);

-- Core allocation behavior and D2A1 calculation compatibility.
select results_eq($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select allocated_amount_cents::text||'|'||currency||'|'||receipt_cleared||'|'||replayed from public.allocate_payment_receipt_to_placement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0c300-0000-0000-0000-000000000001','d2b0a000-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000001',5000)$$,array['5000|USD|false|false']::text[],'uncleared allocation returns exact result');
reset role;
select results_eq($$select gross_allocated_amount_cents::text||'|'||cleared_allocated_amount_cents||'|'||net_cleared_allocated_amount_cents||'|'||requirement_satisfied from public.calculate_placement_financial_clearance('d2b01000-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000001')$$,array['5000|0|0|false']::text[],'allocation before clearance contributes zero cleared');
set local role authenticated;
select lives_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.allocate_payment_receipt_to_placement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0c300-0000-0000-0000-000000000002','d2b0a000-0000-0000-0000-000000000002','d2b08000-0000-0000-0000-000000000001',10000)$$,'cleared partial allocation accepted');
reset role;
select results_eq($$select cleared_allocated_amount_cents::text||'|'||net_cleared_allocated_amount_cents||'|'||requirement_satisfied from public.calculate_placement_financial_clearance('d2b01000-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000001')$$,array['10000|10000|false']::text[],'cleared partial remains unsatisfied');
set local role authenticated;
select lives_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.allocate_payment_receipt_to_placement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0c300-0000-0000-0000-000000000003','d2b0a000-0000-0000-0000-000000000003','d2b08000-0000-0000-0000-000000000001',15000)$$,'second cleared receipt aggregates');
reset role;
select results_eq($$select gross_allocated_amount_cents::text||'|'||cleared_allocated_amount_cents||'|'||net_cleared_allocated_amount_cents||'|'||requirement_satisfied from public.calculate_placement_financial_clearance('d2b01000-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000001')$$,array['30000|25000|25000|true']::text[],'exact net satisfaction works with mixed evidence');
set local role authenticated;
select lives_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.allocate_payment_receipt_to_placement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0c300-0000-0000-0000-000000000004','d2b0a000-0000-0000-0000-000000000007','d2b08000-0000-0000-0000-000000000001',1000)$$,'overpayment allocation accepted');
reset role;
select results_eq($$select net_cleared_allocated_amount_cents::text||'|'||requirement_satisfied from public.calculate_placement_financial_clearance('d2b01000-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000001')$$,array['26000|true']::text[],'overpayment remains satisfied');

-- Allocation may precede clearance; an unapplied cleared receipt contributes zero.
set local role authenticated;
select lives_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.allocate_payment_receipt_to_placement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0c300-0000-0000-0000-000000000008','d2b0a000-0000-0000-0000-000000000008','d2b08000-0000-0000-0000-000000000009',4000)$$,'late-clearance allocation created');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.record_payment_allocation_reversal((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0d300-0000-0000-0000-000000000008',(select payment_allocation_id from public.allocate_payment_receipt_to_placement('d2b01000-0000-0000-0000-000000000001','d2b0c300-0000-0000-0000-000000000008','d2b0a000-0000-0000-0000-000000000008','d2b08000-0000-0000-0000-000000000009',4000)),'refund',1,'2026-01-03','not cleared')$$,'55000','PAYMENT_ALLOCATION_RECEIPT_NOT_CLEARED','uncleared receipt cannot be reversed');
reset role;
select results_eq($$select cleared_allocated_amount_cents::text||'|'||net_cleared_allocated_amount_cents from public.calculate_placement_financial_clearance('d2b01000-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000009')$$,array['0|0']::text[],'allocation initially contributes zero cleared');
set local role authenticated;
select lives_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.clear_payment_receipt((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0a000-0000-0000-0000-000000000008','2026-01-02','settled later')$$,'receipt clears after allocation');
reset role;
select results_eq($$select gross_allocated_amount_cents::text||'|'||cleared_allocated_amount_cents||'|'||net_cleared_allocated_amount_cents||'|'||requirement_satisfied from public.calculate_placement_financial_clearance('d2b01000-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000009')$$,array['4000|4000|4000|false']::text[],'late clearance counts and unapplied cleared receipt contributes zero');

-- Allocation validation, replay, and conflict.
reset role;
create temporary table d2b_allocation_original as select id,allocated_by_membership_id,created_at from public.payment_allocations where operation_id='d2b0c300-0000-0000-0000-000000000001';
grant select on d2b_allocation_original to authenticated;
set local role authenticated;
select results_eq($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000002',true)) select payment_allocation_id::text||'|'||replayed from public.allocate_payment_receipt_to_placement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0c300-0000-0000-0000-000000000001','d2b0a000-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000001',5000)$$,array[(select id::text||'|true' from d2b_allocation_original)],'exact allocation replay returns original');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.allocate_payment_receipt_to_placement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0c300-0000-0000-0000-000000000001','d2b0a000-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000001',5001)$$,'55000','PAYMENT_ALLOCATION_IDEMPOTENCY_CONFLICT','changed amount conflicts');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.allocate_payment_receipt_to_placement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0c300-0000-0000-0000-000000000001','d2b0a000-0000-0000-0000-000000000002','d2b08000-0000-0000-0000-000000000001',5000)$$,'55000','PAYMENT_ALLOCATION_IDEMPOTENCY_CONFLICT','changed receipt conflicts');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.allocate_payment_receipt_to_placement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0c300-0000-0000-0000-000000000001','d2b0a000-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000002',5000)$$,'55000','PAYMENT_ALLOCATION_IDEMPOTENCY_CONFLICT','changed Placement conflicts');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.allocate_payment_receipt_to_placement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0c400-0000-0000-0000-000000000001','d2b0a000-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000012',1)$$,'55000','PLACEMENT_PAYMENT_REQUIREMENT_NOT_FOUND','missing requirement rejected');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.allocate_payment_receipt_to_placement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0c400-0000-0000-0000-000000000002','d2b0a000-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000003',1)$$,'55000','PLACEMENT_CANCELED','canceled Placement rejected');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.allocate_payment_receipt_to_placement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0c400-0000-0000-0000-000000000003','d2b0a000-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000004',1)$$,'55000','PAYMENT_ALLOCATION_PLACEMENT_INVALID_STATE','held Placement rejected');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.allocate_payment_receipt_to_placement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0c400-0000-0000-0000-000000000004','d2b0a000-0000-0000-0000-000000000004','d2b08000-0000-0000-0000-000000000001',1)$$,'55000','PAYMENT_ALLOCATION_ADVERTISER_MISMATCH','advertiser mismatch rejected');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.allocate_payment_receipt_to_placement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0c400-0000-0000-0000-000000000005','d2b0a000-0000-0000-0000-000000000005','d2b08000-0000-0000-0000-000000000001',1)$$,'55000','PAYMENT_ALLOCATION_CURRENCY_MISMATCH','currency mismatch rejected');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.allocate_payment_receipt_to_placement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0c400-0000-0000-0000-000000000006','d2b0a000-0000-0000-0000-000000000006','d2b08000-0000-0000-0000-000000000001',1)$$,'55000','PAYMENT_RECEIPT_STATE_CONFLICT','invalid receipt evidence rejected');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.allocate_payment_receipt_to_placement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0c400-0000-0000-0000-000000000007','d2b0a000-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000001',0)$$,'22023','PAYMENT_ALLOCATION_INVALID','zero allocation rejected');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.allocate_payment_receipt_to_placement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0c400-0000-0000-0000-000000000008','d2b0a000-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000001',-1)$$,'22023','PAYMENT_ALLOCATION_INVALID','negative allocation rejected');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.allocate_payment_receipt_to_placement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0c400-0000-0000-0000-000000000009','d2b0a000-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000001',100000)$$,'23514','PAYMENT_RECEIPT_OVERALLOCATED','receipt ceiling enforced');

-- Prepare one cleared allocation for reversal authorization and semantics.
select lives_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.allocate_payment_receipt_to_placement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0c500-0000-0000-0000-000000000001','d2b0a000-0000-0000-0000-000000000002','d2b08000-0000-0000-0000-000000000002',10000)$$,'reversal source allocation created');
reset role;
create temporary table d2b_reversal_source as select id from public.payment_allocations where operation_id='d2b0c500-0000-0000-0000-000000000001';
grant select on d2b_reversal_source to authenticated;
set local role authenticated;
select lives_ok(format($q$with c as (select set_config('request.jwt.claim.sub',%L,true)) select * from public.record_payment_allocation_reversal((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),%L,(select id from d2b_reversal_source),%L,1,'2026-01-03',%L)$q$,uid,op,kind,reason),label) from (values
 ('d2b00000-0000-0000-0000-000000000001','d2b0d100-0000-0000-0000-000000000001',' REFUND ',' owner reason ','Owner refunds'),
 ('d2b00000-0000-0000-0000-000000000002','d2b0d100-0000-0000-0000-000000000002','dispute','admin reason','Administrator disputes'),
 ('d2b00000-0000-0000-0000-000000000003','d2b0d100-0000-0000-0000-000000000003','chargeback','finance reason','Finance chargebacks')) a(uid,op,kind,reason,label);
select throws_ok(format($q$with c as (select set_config('request.jwt.claim.sub',%L,true)) select * from public.record_payment_allocation_reversal((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),%L,(select id from d2b_reversal_source),'refund',1,'2026-01-03','reason')$q$,uid,op),'42501','NOT_AUTHORIZED',label) from (values
 ('d2b00000-0000-0000-0000-000000000004','d2b0d200-0000-0000-0000-000000000004','Sales Manager reversal denied'),
 ('d2b00000-0000-0000-0000-000000000005','d2b0d200-0000-0000-0000-000000000005','Designer reversal denied'),
 ('d2b00000-0000-0000-0000-000000000006','d2b0d200-0000-0000-0000-000000000006','assigned Salesperson reversal denied'),
 ('d2b00000-0000-0000-0000-000000000007','d2b0d200-0000-0000-0000-000000000007','unassigned Salesperson reversal denied'),
 ('d2b00000-0000-0000-0000-000000000008','d2b0d200-0000-0000-0000-000000000008','Advertiser reversal denied'),
 ('d2b00000-0000-0000-0000-000000000009','d2b0d200-0000-0000-0000-000000000009','inactive reversal denied'),
 ('d2b00000-0000-0000-0000-000000000011','d2b0d200-0000-0000-0000-000000000011','foreign reversal denied')) a(uid,op,label);
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.record_payment_allocation_reversal((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0d300-0000-0000-0000-000000000001',(select id from d2b_reversal_source),'void',1,'2026-01-03','reason')$$,'22023','PAYMENT_ALLOCATION_REVERSAL_INVALID','invalid reversal type rejected');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.record_payment_allocation_reversal((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0d300-0000-0000-0000-000000000002',(select id from d2b_reversal_source),'refund',0,'2026-01-03','reason')$$,'22023','PAYMENT_ALLOCATION_REVERSAL_INVALID','zero reversal rejected');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.record_payment_allocation_reversal((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0d300-0000-0000-0000-000000000003',(select id from d2b_reversal_source),'refund',1,'2026-01-01','reason')$$,'22023','PAYMENT_ALLOCATION_REVERSAL_INVALID','reversal before clearance rejected');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.record_payment_allocation_reversal((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0d300-0000-0000-0000-000000000004',(select id from d2b_reversal_source),'refund',1,now()+interval '1 minute','reason')$$,'22023','PAYMENT_ALLOCATION_REVERSAL_INVALID','future reversal rejected');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.record_payment_allocation_reversal((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0d300-0000-0000-0000-000000000005',(select id from d2b_reversal_source),'refund',1,'2026-01-03','   ')$$,'22023','PAYMENT_ALLOCATION_REVERSAL_INVALID','blank reversal reason rejected');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.record_payment_allocation_reversal((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0d300-0000-0000-0000-000000000006',(select id from d2b_reversal_source),'refund',1,'2026-01-03',repeat('é',1001))$$,'22023','PAYMENT_ALLOCATION_REVERSAL_INVALID','reversal Unicode limit enforced');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.record_payment_allocation_reversal((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0d300-0000-0000-0000-000000000007',(select id from d2b_reversal_source),'refund',10000,'2026-01-03','too much')$$,'23514','PAYMENT_ALLOCATION_OVERREVERSED','overreversal rejected');

-- A refund reduces the exact financial-clearance net.
select lives_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.record_payment_allocation_reversal((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0d400-0000-0000-0000-000000000001',(select payment_allocation_id from public.allocate_payment_receipt_to_placement('d2b01000-0000-0000-0000-000000000001','d2b0c300-0000-0000-0000-000000000003','d2b0a000-0000-0000-0000-000000000003','d2b08000-0000-0000-0000-000000000001',15000)),'refund',2000,'2026-01-03','customer refund')$$,'refund recorded');
reset role;
select results_eq($$select reversed_amount_cents::text||'|'||net_cleared_allocated_amount_cents||'|'||requirement_satisfied from public.calculate_placement_financial_clearance('d2b01000-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000001')$$,array['2000|24000|false']::text[],'refund reduces net and unsatisfies requirement');
reset role;
update public.placements set status='canceled' where id='d2b08000-0000-0000-0000-000000000002';
set local role authenticated;
select lives_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.record_payment_allocation_reversal((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0d400-0000-0000-0000-000000000002',(select id from d2b_reversal_source),'refund',1,'2026-01-03','post cancellation')$$,'reversal remains allowed after cancellation');
reset role;
select results_eq($$select reversal_type from public.payment_allocation_reversals where operation_id in ('d2b0d100-0000-0000-0000-000000000001','d2b0d100-0000-0000-0000-000000000002','d2b0d100-0000-0000-0000-000000000003') order by reversal_type$$,array['chargeback','dispute','refund']::text[],'refund, dispute, and chargeback evidence are exact');
select results_eq($$select cleared_allocated_amount_cents::text||'|'||reversed_amount_cents||'|'||net_cleared_allocated_amount_cents||'|'||requirement_satisfied from public.calculate_placement_financial_clearance('d2b01000-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000002')$$,array['10000|4|9996|false']::text[],'all reversal types reduce net after cancellation');

-- Exact reversal replay preserves immutable evidence; changed payload conflicts.
create temporary table d2b_reversal_original as select id,recorded_by_membership_id,created_at from public.payment_allocation_reversals where operation_id='d2b0d100-0000-0000-0000-000000000001';
grant select on d2b_reversal_original to authenticated;
set local role authenticated;
select results_eq($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000002',true)) select reversal_id::text||'|'||reversal_type||'|'||replayed from public.record_payment_allocation_reversal((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0d100-0000-0000-0000-000000000001',(select id from d2b_reversal_source),' refund ',1,'2026-01-03',' owner reason ')$$,array[(select id::text||'|refund|true' from d2b_reversal_original)],'exact normalized reversal replay');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.record_payment_allocation_reversal((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0d100-0000-0000-0000-000000000001',(select id from d2b_reversal_source),'dispute',1,'2026-01-03','owner reason')$$,'55000','PAYMENT_ALLOCATION_REVERSAL_IDEMPOTENCY_CONFLICT','changed reversal type conflicts');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.record_payment_allocation_reversal((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0d100-0000-0000-0000-000000000001',(select id from d2b_reversal_source),'refund',2,'2026-01-03','owner reason')$$,'55000','PAYMENT_ALLOCATION_REVERSAL_IDEMPOTENCY_CONFLICT','changed reversal amount conflicts');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.record_payment_allocation_reversal((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0d100-0000-0000-0000-000000000001',(select id from d2b_reversal_source),'refund',1,'2026-01-04','owner reason')$$,'55000','PAYMENT_ALLOCATION_REVERSAL_IDEMPOTENCY_CONFLICT','changed reversal timestamp conflicts');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.record_payment_allocation_reversal((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0d100-0000-0000-0000-000000000001',(select id from d2b_reversal_source),'refund',1,'2026-01-03','changed')$$,'55000','PAYMENT_ALLOCATION_REVERSAL_IDEMPOTENCY_CONFLICT','changed reversal reason conflicts');

-- Waiver authorization and idempotency.
select lives_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.waive_placement_payment_requirement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0e100-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000006',' owner waiver ')$$,'Owner waives');
select lives_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000002',true)) select * from public.waive_placement_payment_requirement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0e100-0000-0000-0000-000000000002','d2b08000-0000-0000-0000-000000000007','admin waiver')$$,'Administrator waives');
select throws_ok(format($q$with c as (select set_config('request.jwt.claim.sub',%L,true)) select * from public.waive_placement_payment_requirement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),%L,'d2b08000-0000-0000-0000-000000000008','reason')$q$,uid,op),'42501','NOT_AUTHORIZED',label) from (values
 ('d2b00000-0000-0000-0000-000000000003','d2b0e200-0000-0000-0000-000000000003','Finance waiver denied'),
 ('d2b00000-0000-0000-0000-000000000004','d2b0e200-0000-0000-0000-000000000004','Sales Manager waiver denied'),
 ('d2b00000-0000-0000-0000-000000000005','d2b0e200-0000-0000-0000-000000000005','Designer waiver denied'),
 ('d2b00000-0000-0000-0000-000000000006','d2b0e200-0000-0000-0000-000000000006','Salesperson waiver denied'),
 ('d2b00000-0000-0000-0000-000000000008','d2b0e200-0000-0000-0000-000000000008','Advertiser waiver denied'),
 ('d2b00000-0000-0000-0000-000000000009','d2b0e200-0000-0000-0000-000000000009','inactive waiver denied'),
 ('d2b00000-0000-0000-0000-000000000011','d2b0e200-0000-0000-0000-000000000011','foreign waiver denied')) a(uid,op,label);
reset role;
select results_eq($$select gross_allocated_amount_cents::text||'|'||cleared_allocated_amount_cents||'|'||net_cleared_allocated_amount_cents||'|'||full_waiver_present||'|'||requirement_satisfied from public.calculate_placement_financial_clearance('d2b01000-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000006')$$,array['0|0|0|true|true']::text[],'waiver satisfies without fabricating payment totals');
set local role authenticated;
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.waive_placement_payment_requirement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0e300-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000012','reason')$$,'55000','PLACEMENT_PAYMENT_REQUIREMENT_NOT_FOUND','waiver requires existing requirement');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.waive_placement_payment_requirement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0e300-0000-0000-0000-000000000002','d2b08000-0000-0000-0000-000000000003','reason')$$,'55000','PLACEMENT_CANCELED','canceled waiver rejected');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.waive_placement_payment_requirement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0e300-0000-0000-0000-000000000003','d2b08000-0000-0000-0000-000000000004','reason')$$,'55000','PLACEMENT_PAYMENT_WAIVER_INVALID_STATE','held waiver rejected');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.waive_placement_payment_requirement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0e300-0000-0000-0000-000000000004','d2b08000-0000-0000-0000-000000000008','   ')$$,'22023','PLACEMENT_PAYMENT_WAIVER_INVALID','blank waiver reason rejected');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.waive_placement_payment_requirement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0e300-0000-0000-0000-000000000005','d2b08000-0000-0000-0000-000000000008',repeat('é',1001))$$,'22023','PLACEMENT_PAYMENT_WAIVER_INVALID','waiver Unicode limit enforced');
select results_eq($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000002',true)) select replayed from public.waive_placement_payment_requirement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0e100-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000006','owner waiver')$$,array[true],'exact waiver replay succeeds');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.waive_placement_payment_requirement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0e100-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000006','changed')$$,'55000','PLACEMENT_PAYMENT_WAIVER_IDEMPOTENCY_CONFLICT','changed waiver payload conflicts');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.waive_placement_payment_requirement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0e300-0000-0000-0000-000000000006','d2b08000-0000-0000-0000-000000000006','owner waiver')$$,'55000','PLACEMENT_PAYMENT_WAIVER_ALREADY_EXISTS','second waiver operation rejected');

-- Direct authenticated mutation stays denied.
select throws_ok($$insert into public.payment_allocations(organization_id,receipt_id,payment_requirement_id,placement_id,advertiser_id,allocated_amount_cents,allocated_by_membership_id) values(gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),1,gen_random_uuid())$$,'42501',null,'direct allocation insert denied');
select throws_ok($$update public.payment_allocation_reversals set reason='changed'$$,'42501',null,'direct reversal update denied');
select throws_ok($$delete from public.placement_payment_waivers$$,'42501',null,'direct waiver delete denied');
reset role;

-- Replay preservation, audit minimization, and failure atomicity.
select is((select allocated_by_membership_id||'|'||created_at::text from public.payment_allocations where operation_id='d2b0c300-0000-0000-0000-000000000001'),(select allocated_by_membership_id||'|'||created_at::text from d2b_allocation_original),'allocation replay preserves actor and timestamp');
select is((select recorded_by_membership_id||'|'||created_at::text from public.payment_allocation_reversals where operation_id='d2b0d100-0000-0000-0000-000000000001'),(select recorded_by_membership_id||'|'||created_at::text from d2b_reversal_original),'reversal replay preserves actor and timestamp');
select is((select reversal_type||'|'||reason from public.payment_allocation_reversals where operation_id='d2b0d100-0000-0000-0000-000000000001'),'refund|owner reason','reversal type and reason are normalized once');
select is((select waiving_membership_id from public.placement_payment_waivers where operation_id='d2b0e100-0000-0000-0000-000000000001'),'d2b02000-0000-0000-0000-000000000001'::uuid,'waiver replay preserves original Owner actor');
select ok((select created_at is not null from public.placement_payment_waivers where operation_id='d2b0e100-0000-0000-0000-000000000001'),'waiver replay preserves server timestamp');
select is((select reason from public.placement_payment_waivers where operation_id='d2b0e100-0000-0000-0000-000000000001'),'owner waiver','waiver reason is normalized once');
select results_eq($$select count(*) from public.audit_events where event_type='payment_allocation.created'$$,array[9::bigint],'one audit per first allocation');
select results_eq($$select count(*) from public.audit_events where event_type='payment_allocation_reversal.recorded'$$,array[5::bigint],'one audit per first reversal');
select results_eq($$select count(*) from public.audit_events where event_type='placement_payment_waiver.created'$$,array[2::bigint],'one audit per first waiver');
select ok(not exists(select 1 from public.audit_events where event_type in ('payment_allocation.created','payment_allocation_reversal.recorded','placement_payment_waiver.created') and details ?| array['operation_id','reason','reference','clearance_reference','membership_id','allocated_by_membership_id','recorded_by_membership_id','waiving_membership_id']),'audit excludes operation IDs, reasons, references, and memberships');

create function pg_temp.reject_d2b_audit() returns trigger language plpgsql as $$begin if new.event_type in ('payment_allocation.created','payment_allocation_reversal.recorded','placement_payment_waiver.created') and new.details->>'currency'='USD' then raise exception using errcode='55000',message='FORCED_AUDIT_FAILURE'; end if; return new; end$$;
create trigger d2b_force_audit_failure before insert on public.audit_events for each row execute function pg_temp.reject_d2b_audit();
set local role authenticated;
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.allocate_payment_receipt_to_placement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0cf00-0000-0000-0000-000000000001','d2b0a000-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000008',1)$$,'55000','FORCED_AUDIT_FAILURE','audit failure rolls allocation back');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.record_payment_allocation_reversal((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0df00-0000-0000-0000-000000000001',(select id from d2b_reversal_source),'refund',1,'2026-01-03','forced')$$,'55000','FORCED_AUDIT_FAILURE','audit failure rolls reversal back');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2b00000-0000-0000-0000-000000000001',true)) select * from public.waive_placement_payment_requirement((select 'd2b01000-0000-0000-0000-000000000001'::uuid from c),'d2b0ef00-0000-0000-0000-000000000001','d2b08000-0000-0000-0000-000000000008','forced')$$,'55000','FORCED_AUDIT_FAILURE','audit failure rolls waiver back');
reset role;
select results_eq($$select (select count(*) from public.payment_allocations where operation_id='d2b0cf00-0000-0000-0000-000000000001')::text||'|'||(select count(*) from public.payment_allocation_reversals where operation_id='d2b0df00-0000-0000-0000-000000000001')||'|'||(select count(*) from public.placement_payment_waivers where operation_id='d2b0ef00-0000-0000-0000-000000000001')$$,array['0|0|0']::text[],'forced audit failures leave no financial evidence');
drop trigger d2b_force_audit_failure on public.audit_events;

select * from finish();
rollback;

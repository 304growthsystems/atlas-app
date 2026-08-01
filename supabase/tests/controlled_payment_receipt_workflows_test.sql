begin;
create extension if not exists pgtap;
select no_plan();

-- Catalog and privilege contract.
select has_column('public', 'payment_receipts', 'operation_id', 'receipt operation ID exists');
select col_type_is('public', 'payment_receipts', 'operation_id', 'uuid', 'operation ID is uuid');
select col_is_null('public', 'payment_receipts', 'operation_id', 'legacy receipt operation ID remains nullable');
select has_index('public', 'payment_receipts', 'payment_receipts_org_operation_key', 'partial organization operation key exists');
select ok(
  (select indexdef like '%UNIQUE INDEX%payment_receipts_org_operation_key%organization_id, operation_id%WHERE (operation_id IS NOT NULL)%'
   from pg_catalog.pg_indexes
   where schemaname = 'public' and indexname = 'payment_receipts_org_operation_key'),
  'operation ID uniqueness is tenant-scoped and partial'
);

select has_function('public', 'ensure_placement_payment_requirement', array['uuid','uuid'], 'requirement RPC signature exists');
select has_function('public', 'record_payment_receipt', array['uuid','uuid','uuid','bigint','text','timestamp with time zone','text','text'], 'receipt RPC signature exists');
select has_function('public', 'clear_payment_receipt', array['uuid','uuid','timestamp with time zone','text'], 'clearance RPC signature exists');
select is_definer('public', 'ensure_placement_payment_requirement', array['uuid','uuid'], 'requirement RPC is security definer');
select is_definer('public', 'record_payment_receipt', array['uuid','uuid','uuid','bigint','text','timestamp with time zone','text','text'], 'receipt RPC is security definer');
select is_definer('public', 'clear_payment_receipt', array['uuid','uuid','timestamp with time zone','text'], 'clearance RPC is security definer');

select is((select count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname in ('ensure_placement_payment_requirement','record_payment_receipt','clear_payment_receipt') and pg_catalog.pg_get_userbyid(p.proowner)='postgres'),3::bigint,'all workflow RPCs are owned by postgres');
select is((select count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname in ('ensure_placement_payment_requirement','record_payment_receipt','clear_payment_receipt') and p.proconfig=array['search_path=""']::text[]),3::bigint,'all workflow RPCs have empty search paths');
select is((select count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='ensure_placement_payment_requirement'),1::bigint,'requirement RPC has no overload');
select is((select count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='record_payment_receipt'),1::bigint,'receipt RPC has no overload');
select is((select count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='clear_payment_receipt'),1::bigint,'clearance RPC has no overload');

select is(
  pg_catalog.pg_get_function_result('public.ensure_placement_payment_requirement(uuid,uuid)'::regprocedure),
  'TABLE(payment_requirement_id uuid, placement_id uuid, required_amount_cents bigint, currency text, requirement_basis text, replayed boolean)',
  'requirement result schema is exact'
);
select is(
  pg_catalog.pg_get_function_result('public.record_payment_receipt(uuid,uuid,uuid,bigint,text,timestamp with time zone,text,text)'::regprocedure),
  'TABLE(receipt_id uuid, advertiser_id uuid, gross_amount_cents bigint, currency text, payment_method text, received_at timestamp with time zone, cleared boolean, replayed boolean)',
  'receipt result schema is exact'
);
select is(
  pg_catalog.pg_get_function_result('public.clear_payment_receipt(uuid,uuid,timestamp with time zone,text)'::regprocedure),
  'TABLE(receipt_clearance_id uuid, receipt_id uuid, gross_amount_cents bigint, currency text, cleared_at timestamp with time zone, replayed boolean)',
  'clearance result schema is exact'
);

select function_privs_are('public','ensure_placement_payment_requirement',array['uuid','uuid'],'authenticated',array['EXECUTE'],'only authenticated can execute requirement RPC');
select function_privs_are('public','record_payment_receipt',array['uuid','uuid','uuid','bigint','text','timestamp with time zone','text','text'],'authenticated',array['EXECUTE'],'only authenticated can execute receipt RPC');
select function_privs_are('public','clear_payment_receipt',array['uuid','uuid','timestamp with time zone','text'],'authenticated',array['EXECUTE'],'only authenticated can execute clearance RPC');
select function_privs_are('public','ensure_placement_payment_requirement',array['uuid','uuid'],'anon',array[]::text[],'anon cannot execute requirement RPC');
select function_privs_are('public','record_payment_receipt',array['uuid','uuid','uuid','bigint','text','timestamp with time zone','text','text'],'anon',array[]::text[],'anon cannot execute receipt RPC');
select function_privs_are('public','clear_payment_receipt',array['uuid','uuid','timestamp with time zone','text'],'anon',array[]::text[],'anon cannot execute clearance RPC');
select function_privs_are('public','ensure_placement_payment_requirement',array['uuid','uuid'],'service_role',array[]::text[],'service role cannot execute requirement RPC');
select function_privs_are('public','record_payment_receipt',array['uuid','uuid','uuid','bigint','text','timestamp with time zone','text','text'],'service_role',array[]::text[],'service role cannot execute receipt RPC');
select function_privs_are('public','clear_payment_receipt',array['uuid','uuid','timestamp with time zone','text'],'service_role',array[]::text[],'service role cannot execute clearance RPC');
select ok(not has_function_privilege('public','public.ensure_placement_payment_requirement(uuid,uuid)','EXECUTE'),'PUBLIC cannot execute requirement RPC');
select ok(not has_function_privilege('public','public.record_payment_receipt(uuid,uuid,uuid,bigint,text,timestamp with time zone,text,text)','EXECUTE'),'PUBLIC cannot execute receipt RPC');
select ok(not has_function_privilege('public','public.clear_payment_receipt(uuid,uuid,timestamp with time zone,text)','EXECUTE'),'PUBLIC cannot execute clearance RPC');

select policies_are('public','placement_payment_requirements',array[]::text[],'requirement RLS inventory unchanged');
select policies_are('public','payment_receipts',array[]::text[],'receipt RLS inventory unchanged');
select policies_are('public','payment_receipt_clearances',array[]::text[],'clearance RLS inventory unchanged');
select policies_are('storage','objects',array['artwork_asset_intakes_exact_insert'],'Storage policy inventory unchanged');
select table_privs_are('public','placement_payment_requirements','authenticated',array[]::text[],'authenticated has no direct requirement privileges');
select table_privs_are('public','payment_receipts','authenticated',array[]::text[],'authenticated has no direct receipt privileges');
select table_privs_are('public','payment_receipt_clearances','authenticated',array[]::text[],'authenticated has no direct clearance privileges');
select table_privs_are('public','payment_receipts','service_role',array[]::text[],'service role has no direct receipt privileges');
select trigger_is('public','placement_payment_requirements','placement_payment_requirements_reject_mutation','public','reject_financial_evidence_mutation','requirement immutability remains');
select trigger_is('public','payment_receipts','payment_receipts_reject_mutation','public','reject_financial_evidence_mutation','receipt immutability remains');
select trigger_is('public','payment_receipt_clearances','payment_receipt_clearances_reject_mutation','public','reject_financial_evidence_mutation','clearance immutability remains');

-- Complete authorization fixture.
insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
select ('d2a20000-0000-0000-0000-'||pg_catalog.lpad(n::text,12,'0'))::uuid,
       'd2a2-user-'||n||'@test.local','x','{}',now(),now()
from pg_catalog.generate_series(1,11) as n;

insert into public.organizations(id,name) values
  ('d2a21000-0000-0000-0000-000000000001','D2A2 Org A'),
  ('d2a21000-0000-0000-0000-000000000002','D2A2 Org B');

insert into public.profiles(id,normalized_email,active_organization_id,status)
select ('d2a20000-0000-0000-0000-'||pg_catalog.lpad(n::text,12,'0'))::uuid,
       'd2a2-user-'||n||'@test.local',
       case when n=11 then 'd2a21000-0000-0000-0000-000000000002'::uuid else 'd2a21000-0000-0000-0000-000000000001'::uuid end,
       'active'::public.record_status
from pg_catalog.generate_series(1,11) as n;

insert into public.organization_memberships(id,organization_id,user_id,role,status) values
 ('d2a22000-0000-0000-0000-000000000001','d2a21000-0000-0000-0000-000000000001','d2a20000-0000-0000-0000-000000000001','owner','active'),
 ('d2a22000-0000-0000-0000-000000000002','d2a21000-0000-0000-0000-000000000001','d2a20000-0000-0000-0000-000000000002','administrator','active'),
 ('d2a22000-0000-0000-0000-000000000003','d2a21000-0000-0000-0000-000000000001','d2a20000-0000-0000-0000-000000000003','finance','active'),
 ('d2a22000-0000-0000-0000-000000000004','d2a21000-0000-0000-0000-000000000001','d2a20000-0000-0000-0000-000000000004','sales_manager','active'),
 ('d2a22000-0000-0000-0000-000000000005','d2a21000-0000-0000-0000-000000000001','d2a20000-0000-0000-0000-000000000005','designer','active'),
 ('d2a22000-0000-0000-0000-000000000006','d2a21000-0000-0000-0000-000000000001','d2a20000-0000-0000-0000-000000000006','salesperson','active'),
 ('d2a22000-0000-0000-0000-000000000007','d2a21000-0000-0000-0000-000000000001','d2a20000-0000-0000-0000-000000000007','salesperson','active'),
 ('d2a22000-0000-0000-0000-000000000008','d2a21000-0000-0000-0000-000000000001','d2a20000-0000-0000-0000-000000000008','advertiser','active'),
 ('d2a22000-0000-0000-0000-000000000009','d2a21000-0000-0000-0000-000000000001','d2a20000-0000-0000-0000-000000000009','finance','archived'),
 ('d2a22000-0000-0000-0000-000000000011','d2a21000-0000-0000-0000-000000000002','d2a20000-0000-0000-0000-000000000011','owner','active');

insert into public.advertisers(id,organization_id,name,normalized_name,category) values
 ('d2a24000-0000-0000-0000-000000000001','d2a21000-0000-0000-0000-000000000001','Atlas Advertiser','atlas advertiser','Retail'),
 ('d2a24000-0000-0000-0000-000000000002','d2a21000-0000-0000-0000-000000000001','Second Advertiser','second advertiser','Food'),
 ('d2a24000-0000-0000-0000-000000000003','d2a21000-0000-0000-0000-000000000002','Foreign Advertiser','foreign advertiser','Retail');

insert into public.campaigns(id,organization_id,name,territory,product_type,currency,publication_date,sales_deadline,artwork_deadline,proof_deadline,print_deadline,mailing_quantity,estimated_printing_cost_cents,estimated_postage_cost_cents,configured_slot_count,standard_slot_price_cents,category_exclusivity_enabled,status) values
 ('d2a25000-0000-0000-0000-000000000001','d2a21000-0000-0000-0000-000000000001','D2A2 Campaign','A','Postcard','USD','2028-05-05','2028-05-01','2028-05-02','2028-05-03','2028-05-04',100,0,0,6,25000,false,'selling');

insert into public.campaign_slots(id,organization_id,campaign_id,identifier,side_or_section,status,standard_price_cents,currency)
select ('d2a26000-0000-0000-0000-'||pg_catalog.lpad(n::text,12,'0'))::uuid,
 'd2a21000-0000-0000-0000-000000000001','d2a25000-0000-0000-0000-000000000001','Slot '||n,'Section','reserved',25000,
 case when n=6 then 'EUR' else 'USD' end
from pg_catalog.generate_series(1,6) as n;

insert into public.opportunities(id,organization_id,advertiser_id,campaign_id,assigned_membership_id,stage) values
 ('d2a27000-0000-0000-0000-000000000001','d2a21000-0000-0000-0000-000000000001','d2a24000-0000-0000-0000-000000000001','d2a25000-0000-0000-0000-000000000001','d2a22000-0000-0000-0000-000000000006','reserved');

insert into public.placements(id,organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency,category) values
 ('d2a28000-0000-0000-0000-000000000001','d2a21000-0000-0000-0000-000000000001','d2a25000-0000-0000-0000-000000000001','d2a26000-0000-0000-0000-000000000001','d2a24000-0000-0000-0000-000000000001','d2a27000-0000-0000-0000-000000000001','d2a22000-0000-0000-0000-000000000006','reserved',25000,'USD','Retail'),
 ('d2a28000-0000-0000-0000-000000000002','d2a21000-0000-0000-0000-000000000001','d2a25000-0000-0000-0000-000000000001','d2a26000-0000-0000-0000-000000000002','d2a24000-0000-0000-0000-000000000001','d2a27000-0000-0000-0000-000000000001','d2a22000-0000-0000-0000-000000000006','confirmed',26000,'USD','Retail'),
 ('d2a28000-0000-0000-0000-000000000003','d2a21000-0000-0000-0000-000000000001','d2a25000-0000-0000-0000-000000000001','d2a26000-0000-0000-0000-000000000003','d2a24000-0000-0000-0000-000000000001','d2a27000-0000-0000-0000-000000000001','d2a22000-0000-0000-0000-000000000006','canceled',25000,'USD','Retail'),
 ('d2a28000-0000-0000-0000-000000000004','d2a21000-0000-0000-0000-000000000001','d2a25000-0000-0000-0000-000000000001','d2a26000-0000-0000-0000-000000000004','d2a24000-0000-0000-0000-000000000001','d2a27000-0000-0000-0000-000000000001','d2a22000-0000-0000-0000-000000000006','held',25000,'USD','Retail'),
 ('d2a28000-0000-0000-0000-000000000005','d2a21000-0000-0000-0000-000000000001','d2a25000-0000-0000-0000-000000000001','d2a26000-0000-0000-0000-000000000005','d2a24000-0000-0000-0000-000000000001','d2a27000-0000-0000-0000-000000000001','d2a22000-0000-0000-0000-000000000006','reserved',0,'USD','Retail'),
 ('d2a28000-0000-0000-0000-000000000006','d2a21000-0000-0000-0000-000000000001','d2a25000-0000-0000-0000-000000000001','d2a26000-0000-0000-0000-000000000006','d2a24000-0000-0000-0000-000000000001','d2a27000-0000-0000-0000-000000000001','d2a22000-0000-0000-0000-000000000006','reserved',25000,'EUR','Retail');

-- Unauthenticated denial for every workflow.
select throws_ok($$select * from public.ensure_placement_payment_requirement('d2a21000-0000-0000-0000-000000000001','d2a28000-0000-0000-0000-000000000001')$$,'28000','AUTH_REQUIRED','requirement requires authentication');
select throws_ok($$select * from public.record_payment_receipt('d2a21000-0000-0000-0000-000000000001','d2a2a000-0000-0000-0000-000000000001','d2a24000-0000-0000-0000-000000000001',1000,'USD','2026-01-01 10:00Z','ach',null)$$,'28000','AUTH_REQUIRED','receipt requires authentication');
select throws_ok($$select * from public.clear_payment_receipt('d2a21000-0000-0000-0000-000000000001','d2a2b000-0000-0000-0000-000000000001','2026-01-01 11:00Z',null)$$,'28000','AUTH_REQUIRED','clearance requires authentication');

set local role authenticated;

-- Owner creates the exact reserved-placement requirement.
select results_eq(
  $$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000001',true)) select placement_id::text||'|'||required_amount_cents||'|'||currency||'|'||requirement_basis||'|'||replayed from public.ensure_placement_payment_requirement((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),'d2a28000-0000-0000-0000-000000000001')$$,
  array['d2a28000-0000-0000-0000-000000000001|25000|USD|full_sale_price|false']::text[],
  'Owner creates exact full-price requirement'
);
reset role;
create temporary table d2a2_requirement_original as
select id,created_by_membership_id,created_at from public.placement_payment_requirements where placement_id='d2a28000-0000-0000-0000-000000000001';
set local role authenticated;

select lives_ok($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000002',true)) select * from public.ensure_placement_payment_requirement((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),'d2a28000-0000-0000-0000-000000000001')$$,'Administrator can replay requirement');
select lives_ok($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000003',true)) select * from public.ensure_placement_payment_requirement((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),'d2a28000-0000-0000-0000-000000000001')$$,'Finance can replay requirement');

select throws_ok(format($q$with c as (select set_config('request.jwt.claim.sub',%L,true)) select * from public.ensure_placement_payment_requirement((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),'d2a28000-0000-0000-0000-000000000001')$q$,uid),'42501','NOT_AUTHORIZED',label)
from (values
 ('d2a20000-0000-0000-0000-000000000004','Sales Manager denied requirement'),
 ('d2a20000-0000-0000-0000-000000000005','Designer denied requirement'),
 ('d2a20000-0000-0000-0000-000000000006','assigned Salesperson denied requirement'),
 ('d2a20000-0000-0000-0000-000000000007','unassigned Salesperson denied requirement'),
 ('d2a20000-0000-0000-0000-000000000008','Advertiser denied requirement'),
 ('d2a20000-0000-0000-0000-000000000009','inactive membership denied requirement'),
 ('d2a20000-0000-0000-0000-000000000011','foreign membership denied requirement')) as denied(uid,label);

select lives_ok($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000001',true)) select * from public.ensure_placement_payment_requirement((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),'d2a28000-0000-0000-0000-000000000002')$$,'confirmed Placement accepted');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000001',true)) select * from public.ensure_placement_payment_requirement((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),'d2a28000-0000-0000-0000-000000000003')$$,'55000','PLACEMENT_CANCELED','canceled Placement rejected');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000001',true)) select * from public.ensure_placement_payment_requirement((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),'d2a28000-0000-0000-0000-000000000004')$$,'55000','PLACEMENT_PAYMENT_REQUIREMENT_INVALID_STATE','held Placement rejected');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000001',true)) select * from public.ensure_placement_payment_requirement((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),'d2a28000-0000-0000-0000-000000000005')$$,'55000','PLACEMENT_PAYMENT_REQUIREMENT_INVALID_STATE','zero sale price rejected');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000001',true)) select * from public.ensure_placement_payment_requirement((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),'d2a28000-0000-0000-0000-000000000006')$$,'55000','PLACEMENT_PAYMENT_RELATIONSHIP_CONFLICT','detectable placement relationship conflict rejected');

-- Receipts: every supported method, normalization, exact replay, and conflicts.
select lives_ok(format($q$with c as (select set_config('request.jwt.claim.sub',%L,true)) select * from public.record_payment_receipt((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),%L,%L,1000,' usd ','2026-01-01 10:00Z',%L,%L)$q$,uid,operation_id,advertiser_id,method,reference),label)
from (values
 ('d2a20000-0000-0000-0000-000000000001','d2a2a000-0000-0000-0000-000000000001','d2a24000-0000-0000-0000-000000000001','cash','   ','Owner records cash'),
 ('d2a20000-0000-0000-0000-000000000002','d2a2a000-0000-0000-0000-000000000002','d2a24000-0000-0000-0000-000000000001','check','check 2','Administrator records check'),
 ('d2a20000-0000-0000-0000-000000000003','d2a2a000-0000-0000-0000-000000000003','d2a24000-0000-0000-0000-000000000001','ach','ach 3','Finance records ACH'),
 ('d2a20000-0000-0000-0000-000000000001','d2a2a000-0000-0000-0000-000000000004','d2a24000-0000-0000-0000-000000000001','card','card 4','card method accepted'),
 ('d2a20000-0000-0000-0000-000000000001','d2a2a000-0000-0000-0000-000000000005','d2a24000-0000-0000-0000-000000000001','money_order','mo 5','money order method accepted'),
 ('d2a20000-0000-0000-0000-000000000001','d2a2a000-0000-0000-0000-000000000006','d2a24000-0000-0000-0000-000000000001','other','other 6','other method accepted')) as methods(uid,operation_id,advertiser_id,method,reference,label);

select throws_ok(format($q$with c as (select set_config('request.jwt.claim.sub',%L,true)) select * from public.record_payment_receipt((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),%L,'d2a24000-0000-0000-0000-000000000001',1000,'USD','2026-01-01 10:00Z','ach',null)$q$,uid,operation_id),'42501','NOT_AUTHORIZED',label)
from (values
 ('d2a20000-0000-0000-0000-000000000004','d2a2a100-0000-0000-0000-000000000004','Sales Manager denied receipt'),
 ('d2a20000-0000-0000-0000-000000000005','d2a2a100-0000-0000-0000-000000000005','Designer denied receipt'),
 ('d2a20000-0000-0000-0000-000000000006','d2a2a100-0000-0000-0000-000000000006','assigned Salesperson denied receipt'),
 ('d2a20000-0000-0000-0000-000000000007','d2a2a100-0000-0000-0000-000000000007','unassigned Salesperson denied receipt'),
 ('d2a20000-0000-0000-0000-000000000008','d2a2a100-0000-0000-0000-000000000008','Advertiser denied receipt'),
 ('d2a20000-0000-0000-0000-000000000009','d2a2a100-0000-0000-0000-000000000009','inactive membership denied receipt'),
 ('d2a20000-0000-0000-0000-000000000011','d2a2a100-0000-0000-0000-000000000011','foreign membership denied receipt')) as denied(uid,operation_id,label);

select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000001',true)) select * from public.record_payment_receipt((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),'d2a2a200-0000-0000-0000-000000000001','d2a24000-0000-0000-0000-000000000001',0,'USD','2026-01-01','ach',null)$$,'22023','PAYMENT_RECEIPT_INVALID','zero receipt rejected');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000001',true)) select * from public.record_payment_receipt((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),'d2a2a200-0000-0000-0000-000000000002','d2a24000-0000-0000-0000-000000000001',-1,'USD','2026-01-01','ach',null)$$,'22023','PAYMENT_RECEIPT_INVALID','negative receipt rejected');
select throws_ok($$select 9223372036854775808::bigint$$,'22003',null,'overflow is rejected before mutation');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000001',true)) select * from public.record_payment_receipt((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),'d2a2a200-0000-0000-0000-000000000003','d2a24000-0000-0000-0000-000000000001',1,'US','2026-01-01','ach',null)$$,'22023','PAYMENT_RECEIPT_INVALID','invalid currency rejected');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000001',true)) select * from public.record_payment_receipt((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),'d2a2a200-0000-0000-0000-000000000004','d2a24000-0000-0000-0000-000000000001',1,'USD',now()+interval '1 minute','ach',null)$$,'22023','PAYMENT_RECEIPT_INVALID','future receipt timestamp rejected');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000001',true)) select * from public.record_payment_receipt((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),'d2a2a200-0000-0000-0000-000000000005','d2a24000-0000-0000-0000-000000000001',1,'USD','2026-01-01','wire',null)$$,'22023','PAYMENT_RECEIPT_INVALID','unknown payment method rejected');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000001',true)) select * from public.record_payment_receipt((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),'d2a2a200-0000-0000-0000-000000000006','d2a24000-0000-0000-0000-000000000001',1,'USD','2026-01-01','ach',repeat('é',161))$$,'22023','PAYMENT_RECEIPT_INVALID','receipt reference Unicode code-point limit enforced');

reset role;
create temporary table d2a2_receipt_original as select id,recorded_by_membership_id,created_at from public.payment_receipts where operation_id='d2a2a000-0000-0000-0000-000000000003';
grant select on d2a2_receipt_original to authenticated;
set local role authenticated;
select results_eq($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000003',true)) select receipt_id::text||'|'||currency||'|'||payment_method||'|'||cleared||'|'||replayed from public.record_payment_receipt((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),'d2a2a000-0000-0000-0000-000000000003','d2a24000-0000-0000-0000-000000000001',1000,'usd','2026-01-01 10:00Z',' ACH ',' ach 3 ')$$,
  array[(select id::text||'|USD|ach|false|true' from d2a2_receipt_original)],'exact normalized receipt replay returns original');

select throws_ok(format($q$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000003',true)) select * from public.record_payment_receipt((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),'d2a2a000-0000-0000-0000-000000000003',%L,%s,%L,%L,%L,%L)$q$,advertiser_id,amount,currency,received_at,method,reference),'55000','PAYMENT_RECEIPT_IDEMPOTENCY_CONFLICT',label)
from (values
 ('d2a24000-0000-0000-0000-000000000001','1001','USD','2026-01-01 10:00Z','ach','ach 3','operation conflict on amount'),
 ('d2a24000-0000-0000-0000-000000000002','1000','USD','2026-01-01 10:00Z','ach','ach 3','operation conflict on advertiser'),
 ('d2a24000-0000-0000-0000-000000000001','1000','EUR','2026-01-01 10:00Z','ach','ach 3','operation conflict on currency'),
 ('d2a24000-0000-0000-0000-000000000001','1000','USD','2026-01-01 10:00Z','card','ach 3','operation conflict on method'),
 ('d2a24000-0000-0000-0000-000000000001','1000','USD','2026-01-01 10:01Z','ach','ach 3','operation conflict on timestamp'),
 ('d2a24000-0000-0000-0000-000000000001','1000','USD','2026-01-01 10:00Z','ach','changed','operation conflict on reference')) as conflict(advertiser_id,amount,currency,received_at,method,reference,label);
select lives_ok($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000003',true)) select * from public.record_payment_receipt((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),'d2a2a000-0000-0000-0000-000000000099','d2a24000-0000-0000-0000-000000000001',1000,'USD','2026-01-01 10:00Z','ach','ach 3')$$,'same business fields with another operation ID create another receipt');

-- Clearance authorization and evidence semantics.
select results_eq($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000001',true)) select gross_amount_cents::text||'|'||currency||'|'||cleared_at::text||'|'||replayed from public.clear_payment_receipt((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),(select receipt_id from public.record_payment_receipt('d2a21000-0000-0000-0000-000000000001','d2a2a000-0000-0000-0000-000000000001','d2a24000-0000-0000-0000-000000000001',1000,'USD','2026-01-01 10:00Z','cash','   ')),'2026-01-01 11:00Z','  settled  ')$$,
  array['1000|USD|2026-01-01 11:00:00+00|false']::text[],'Owner clears full receipt');
reset role;
create temporary table d2a2_clearance_original as select id,receipt_id,cleared_by_membership_id,created_at from public.payment_receipt_clearances limit 1;
grant select on d2a2_clearance_original to authenticated;
set local role authenticated;
select lives_ok($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000002',true)) select * from public.clear_payment_receipt((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),(select receipt_id from d2a2_clearance_original),'2026-01-01 11:00Z','settled')$$,'Administrator can replay clearance');
select lives_ok($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000003',true)) select * from public.clear_payment_receipt((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),(select receipt_id from d2a2_clearance_original),'2026-01-01 11:00Z','settled')$$,'Finance can replay clearance');

select throws_ok(format($q$with c as (select set_config('request.jwt.claim.sub',%L,true)) select * from public.clear_payment_receipt((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),(select receipt_id from d2a2_clearance_original),'2026-01-01 11:00Z','settled')$q$,uid),'42501','NOT_AUTHORIZED',label)
from (values
 ('d2a20000-0000-0000-0000-000000000004','Sales Manager denied clearance'),
 ('d2a20000-0000-0000-0000-000000000005','Designer denied clearance'),
 ('d2a20000-0000-0000-0000-000000000006','assigned Salesperson denied clearance'),
 ('d2a20000-0000-0000-0000-000000000007','unassigned Salesperson denied clearance'),
 ('d2a20000-0000-0000-0000-000000000008','Advertiser denied clearance'),
 ('d2a20000-0000-0000-0000-000000000009','inactive membership denied clearance'),
 ('d2a20000-0000-0000-0000-000000000011','foreign membership denied clearance')) as denied(uid,label);

select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000003',true)) select * from public.clear_payment_receipt((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),(select receipt_id from d2a2_clearance_original),'2026-01-01 09:59Z',null)$$,'22023','PAYMENT_RECEIPT_CLEARANCE_INVALID','clearance before receipt rejected');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000003',true)) select * from public.clear_payment_receipt((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),(select receipt_id from d2a2_clearance_original),now()+interval '1 minute',null)$$,'22023','PAYMENT_RECEIPT_CLEARANCE_INVALID','future clearance rejected');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000003',true)) select * from public.clear_payment_receipt((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),(select receipt_id from d2a2_clearance_original),'2026-01-01 11:00Z',repeat('é',161))$$,'22023','PAYMENT_RECEIPT_CLEARANCE_INVALID','clearance reference Unicode limit enforced');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000003',true)) select * from public.clear_payment_receipt((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),(select receipt_id from d2a2_clearance_original),'2026-01-01 11:01Z','settled')$$,'55000','PAYMENT_RECEIPT_CLEARANCE_CONFLICT','different clearance evidence conflicts');
select lives_ok($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000003',true)) select * from public.clear_payment_receipt((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),(select receipt_id from public.record_payment_receipt('d2a21000-0000-0000-0000-000000000001','d2a2a000-0000-0000-0000-000000000002','d2a24000-0000-0000-0000-000000000001',1000,'USD','2026-01-01 10:00Z','check','check 2')),'2026-01-01 11:00Z','   ')$$,'blank clearance reference accepted');

-- Direct mutation remains denied.
select throws_ok($$insert into public.payment_receipts(organization_id,advertiser_id,gross_amount_cents,currency,received_at,payment_method,recorded_by_membership_id) values('d2a21000-0000-0000-0000-000000000001','d2a24000-0000-0000-0000-000000000001',1,'USD',now(),'cash','d2a22000-0000-0000-0000-000000000001')$$,'42501',null,'direct authenticated receipt insert denied');
select throws_ok($$update public.payment_receipts set gross_amount_cents=2$$,'42501',null,'direct authenticated receipt update denied');
select throws_ok($$delete from public.payment_receipts$$,'42501',null,'direct authenticated receipt delete denied');
reset role;

-- Original evidence and audit data are preserved; no secrets leak to audit.
select is((select created_by_membership_id||'|'||created_at::text from public.placement_payment_requirements where placement_id='d2a28000-0000-0000-0000-000000000001'),(select created_by_membership_id||'|'||created_at::text from d2a2_requirement_original),'requirement replay preserves creator and timestamp');
select is((select recorded_by_membership_id||'|'||created_at::text from public.payment_receipts where operation_id='d2a2a000-0000-0000-0000-000000000003'),(select recorded_by_membership_id||'|'||created_at::text from d2a2_receipt_original),'receipt replay preserves recorder and timestamp');
select is((select cleared_by_membership_id||'|'||created_at::text from public.payment_receipt_clearances where id=(select id from d2a2_clearance_original)),(select cleared_by_membership_id||'|'||created_at::text from d2a2_clearance_original),'clearance replay preserves clearer and timestamp');
select results_eq($$select count(*) from public.audit_events where event_type='placement_payment_requirement.created' and details->>'placement_id'='d2a28000-0000-0000-0000-000000000001'$$,array[1::bigint],'requirement replay adds no audit');
select results_eq($$select count(*) from public.audit_events where event_type='payment_receipt.recorded' and entity_id=(select id from public.payment_receipts where operation_id='d2a2a000-0000-0000-0000-000000000003')$$,array[1::bigint],'receipt replay and conflicts add no audit');
select results_eq($$select count(*) from public.audit_events where event_type='payment_receipt.cleared' and entity_id=(select id from d2a2_clearance_original)$$,array[1::bigint],'clearance replay and conflict add no audit');
select ok(not exists(select 1 from public.audit_events where details ?| array['reference','clearance_reference','operation_id','recorded_by_membership_id','cleared_by_membership_id']),'audit details exclude sensitive and raw identity fields');
select is((select reference from public.payment_receipts where operation_id='d2a2a000-0000-0000-0000-000000000001'),null::text,'blank receipt reference stored null');
select is((select clearance_reference from public.payment_receipt_clearances where id=(select id from d2a2_clearance_original)),'settled','clearance reference trimmed');
select is((select c.clearance_reference from public.payment_receipt_clearances c join public.payment_receipts r on r.id=c.receipt_id where r.operation_id='d2a2a000-0000-0000-0000-000000000002'),null::text,'blank clearance reference stored null');
select results_eq($$select count(*) from public.payment_receipt_clearances where receipt_id=(select id from public.payment_receipts where operation_id='d2a2a000-0000-0000-0000-000000000003')$$,array[0::bigint],'receipt creation does not imply clearance');
select results_eq($$select count(*) from public.payment_allocations where organization_id='d2a21000-0000-0000-0000-000000000001'$$,array[0::bigint],'workflows create no allocations');

-- Stale immutable requirement fails closed.
update public.placements set sale_price_cents=25001 where id='d2a28000-0000-0000-0000-000000000001';
set local role authenticated;
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000001',true)) select * from public.ensure_placement_payment_requirement((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),'d2a28000-0000-0000-0000-000000000001')$$,'55000','PLACEMENT_PAYMENT_REQUIREMENT_CONFLICT','stale requirement fails closed');
reset role;
update public.placements set sale_price_cents=25000 where id='d2a28000-0000-0000-0000-000000000001';

-- D2A1 calculation remains allocation-dependent after requirement, receipt, and clearance.
select results_eq(
  $$select required_amount_cents::text||'|'||gross_allocated_amount_cents||'|'||cleared_allocated_amount_cents||'|'||net_cleared_allocated_amount_cents||'|'||requirement_satisfied from public.calculate_placement_financial_clearance('d2a21000-0000-0000-0000-000000000001','d2a28000-0000-0000-0000-000000000001')$$,
  array['25000|0|0|0|false']::text[],
  'clearance without allocation does not satisfy requirement'
);

-- Forced audit failures prove mutation/audit atomicity for every workflow.
insert into public.campaign_slots(id,organization_id,campaign_id,identifier,side_or_section,status,standard_price_cents,currency) values
 ('d2a26000-0000-0000-0000-000000000007','d2a21000-0000-0000-0000-000000000001','d2a25000-0000-0000-0000-000000000001','Slot 7','Section','reserved',33333,'USD');
insert into public.placements(id,organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency,category) values
 ('d2a28000-0000-0000-0000-000000000007','d2a21000-0000-0000-0000-000000000001','d2a25000-0000-0000-0000-000000000001','d2a26000-0000-0000-0000-000000000007','d2a24000-0000-0000-0000-000000000001','d2a27000-0000-0000-0000-000000000001','d2a22000-0000-0000-0000-000000000006','reserved',33333,'USD','Retail');
insert into public.payment_receipts(id,organization_id,advertiser_id,gross_amount_cents,currency,received_at,payment_method,reference,recorded_by_membership_id,operation_id) values
 ('d2a2b000-0000-0000-0000-000000000088','d2a21000-0000-0000-0000-000000000001','d2a24000-0000-0000-0000-000000000001',8888,'USD','2026-01-01 10:00Z','ach',null,'d2a22000-0000-0000-0000-000000000001','d2a2a000-0000-0000-0000-000000000088');
create function pg_temp.reject_d2a2_audit() returns trigger language plpgsql as $$begin if (new.event_type='placement_payment_requirement.created' and new.details->>'required_amount_cents'='33333') or (new.event_type='payment_receipt.recorded' and new.details->>'gross_amount_cents'='7777') or (new.event_type='payment_receipt.cleared' and new.details->>'gross_amount_cents'='8888') then raise exception using errcode='55000',message='FORCED_AUDIT_FAILURE'; end if; return new; end$$;
create trigger d2a2_force_audit_failure before insert on public.audit_events for each row execute function pg_temp.reject_d2a2_audit();
set local role authenticated;
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000001',true)) select * from public.ensure_placement_payment_requirement((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),'d2a28000-0000-0000-0000-000000000007')$$,'55000','FORCED_AUDIT_FAILURE','audit failure rolls requirement mutation back');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000001',true)) select * from public.record_payment_receipt((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),'d2a2af00-0000-0000-0000-000000000001','d2a24000-0000-0000-0000-000000000001',7777,'USD','2026-01-01','ach',null)$$,'55000','FORCED_AUDIT_FAILURE','audit failure rolls receipt mutation back');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d2a20000-0000-0000-0000-000000000001',true)) select * from public.clear_payment_receipt((select 'd2a21000-0000-0000-0000-000000000001'::uuid from c),'d2a2b000-0000-0000-0000-000000000088','2026-01-01 11:00Z',null)$$,'55000','FORCED_AUDIT_FAILURE','audit failure rolls clearance mutation back');
reset role;
select results_eq($$select count(*) from public.placement_payment_requirements where placement_id='d2a28000-0000-0000-0000-000000000007'$$,array[0::bigint],'no requirement remains without audit');
select results_eq($$select count(*) from public.payment_receipts where operation_id='d2a2af00-0000-0000-0000-000000000001'$$,array[0::bigint],'no receipt remains without audit');
select results_eq($$select count(*) from public.payment_receipt_clearances where receipt_id='d2a2b000-0000-0000-0000-000000000088'$$,array[0::bigint],'no clearance remains without audit');
drop trigger d2a2_force_audit_failure on public.audit_events;

select * from finish();
rollback;

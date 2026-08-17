begin;
create extension if not exists pgtap;
select no_plan();

select has_function('public','get_campaign_sale_detail',array['uuid','uuid'],'role-minimal campaign sale detail RPC exists');
select has_function('public','get_campaign_edit_context',array['uuid','uuid'],'campaign edit context RPC exists');
select has_function('public','get_campaign_report_metrics',array['uuid'],'campaign report metrics RPC exists');
select function_privs_are('public','get_campaign_sale_detail',array['uuid','uuid'],'authenticated',array['EXECUTE'],'campaign detail is authenticated-only callable');
select function_privs_are('public','get_campaign_edit_context',array['uuid','uuid'],'authenticated',array['EXECUTE'],'campaign edit is authenticated-only callable');
select function_privs_are('public','get_campaign_report_metrics',array['uuid'],'authenticated',array['EXECUTE'],'campaign report is authenticated-only callable');

select policies_are('public','campaigns',array['campaigns_select_selected_internal'],'campaign reads use selected-workspace RLS');
select policies_are('public','campaign_slots',array['slots_select_selected_internal'],'slot reads use selected-workspace RLS');
select ok(has_column_privilege('authenticated','public.campaigns','name','SELECT'),'authenticated can read safe campaign identity');
select ok(has_column_privilege('authenticated','public.campaign_slots','status','SELECT'),'authenticated can read safe slot state');
select ok(not has_column_privilege('authenticated','public.campaigns','standard_slot_price_cents','SELECT'),'standard campaign pricing is not directly readable');
select ok(not has_column_privilege('authenticated','public.campaigns','estimated_printing_cost_cents','SELECT'),'printing cost is not directly readable');
select ok(not has_column_privilege('authenticated','public.campaigns','estimated_postage_cost_cents','SELECT'),'postage cost is not directly readable');
select ok(not has_column_privilege('authenticated','public.campaign_slots','standard_price_cents','SELECT'),'standard slot pricing is not directly readable');

insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at) values
 ('a1100000-0000-4000-8000-000000000001','owner-a1@example.com','x','{}',now(),now()),
 ('a1100000-0000-4000-8000-000000000002','designer-a1@example.com','x','{}',now(),now()),
 ('a1100000-0000-4000-8000-000000000003','finance-a1@example.com','x','{}',now(),now());
insert into public.organizations(id,name) values
 ('a1200000-0000-4000-8000-000000000001','A1 Selected'),
 ('a1200000-0000-4000-8000-000000000002','A1 Other');
insert into public.organization_memberships(id,organization_id,user_id,role,status) values
 ('a1300000-0000-4000-8000-000000000001','a1200000-0000-4000-8000-000000000001','a1100000-0000-4000-8000-000000000001','owner','active'),
 ('a1300000-0000-4000-8000-000000000002','a1200000-0000-4000-8000-000000000002','a1100000-0000-4000-8000-000000000001','owner','active'),
 ('a1300000-0000-4000-8000-000000000003','a1200000-0000-4000-8000-000000000001','a1100000-0000-4000-8000-000000000002','designer','active'),
 ('a1300000-0000-4000-8000-000000000004','a1200000-0000-4000-8000-000000000001','a1100000-0000-4000-8000-000000000003','finance','active');
insert into public.profiles(id,display_name,normalized_email,active_organization_id,status) values
 ('a1100000-0000-4000-8000-000000000001','Owner A1','owner-a1@example.com','a1200000-0000-4000-8000-000000000001','active'),
 ('a1100000-0000-4000-8000-000000000002','Designer A1','designer-a1@example.com','a1200000-0000-4000-8000-000000000001','active'),
 ('a1100000-0000-4000-8000-000000000003','Finance A1','finance-a1@example.com','a1200000-0000-4000-8000-000000000001','active')
on conflict(id) do update set active_organization_id=excluded.active_organization_id,status=excluded.status;

insert into public.campaigns(id,organization_id,name,territory,product_type,currency,publication_date,sales_deadline,artwork_deadline,proof_deadline,print_deadline,mailing_quantity,estimated_printing_cost_cents,estimated_postage_cost_cents,configured_slot_count,standard_slot_price_cents,category_exclusivity_enabled,status) values
 ('a1400000-0000-4000-8000-000000000001','a1200000-0000-4000-8000-000000000001','Selected Postcard','North','Postcard','USD','2028-03-05','2028-03-01','2028-03-02','2028-03-03','2028-03-04',1000,11111,22222,1,33333,false,'selling'),
 ('a1400000-0000-4000-8000-000000000002','a1200000-0000-4000-8000-000000000002','Other Postcard','South','Postcard','USD','2028-03-05','2028-03-01','2028-03-02','2028-03-03','2028-03-04',1000,44444,55555,1,66666,false,'selling');
insert into public.campaign_slots(id,organization_id,campaign_id,identifier,side_or_section,status,standard_price_cents,currency) values
 ('a1500000-0000-4000-8000-000000000001','a1200000-0000-4000-8000-000000000001','a1400000-0000-4000-8000-000000000001','A-01','Front','reserved',33333,'USD'),
 ('a1500000-0000-4000-8000-000000000002','a1200000-0000-4000-8000-000000000002','a1400000-0000-4000-8000-000000000002','B-01','Back','available',66666,'USD');
insert into public.advertisers(id,organization_id,name,normalized_name,category,status) values
 ('a1600000-0000-4000-8000-000000000001','a1200000-0000-4000-8000-000000000001','Atlas Dental','atlas dental','Dental','active');
insert into public.opportunities(id,organization_id,advertiser_id,campaign_id,assigned_membership_id,stage,estimated_value_cents) values
 ('a1700000-0000-4000-8000-000000000001','a1200000-0000-4000-8000-000000000001','a1600000-0000-4000-8000-000000000001','a1400000-0000-4000-8000-000000000001','a1300000-0000-4000-8000-000000000001','reserved',33333);
insert into public.placements(id,organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency,category) values
 ('a1800000-0000-4000-8000-000000000001','a1200000-0000-4000-8000-000000000001','a1400000-0000-4000-8000-000000000001','a1500000-0000-4000-8000-000000000001','a1600000-0000-4000-8000-000000000001','a1700000-0000-4000-8000-000000000001','a1300000-0000-4000-8000-000000000001','reserved',33333,'USD','Dental');

set local role authenticated;
set local "request.jwt.claim.sub"='a1100000-0000-4000-8000-000000000002';
select ok((public.get_campaign_sale_detail('a1200000-0000-4000-8000-000000000001','a1400000-0000-4000-8000-000000000001')->'campaign'->'standard_slot_price_cents') = 'null'::jsonb,'Designer campaign standard price is null at the database boundary');
select ok((public.get_campaign_sale_detail('a1200000-0000-4000-8000-000000000001','a1400000-0000-4000-8000-000000000001')->'campaign'->'estimated_printing_cost_cents') = 'null'::jsonb,'Designer printing cost is null at the database boundary');
select ok((public.get_campaign_sale_detail('a1200000-0000-4000-8000-000000000001','a1400000-0000-4000-8000-000000000001')->'campaign'->'estimated_postage_cost_cents') = 'null'::jsonb,'Designer postage cost is null at the database boundary');
select ok((public.get_campaign_sale_detail('a1200000-0000-4000-8000-000000000001','a1400000-0000-4000-8000-000000000001')->'slots'->0->'standard_price_cents') = 'null'::jsonb,'Designer slot price is null at the database boundary');
select ok((public.get_campaign_sale_detail('a1200000-0000-4000-8000-000000000001','a1400000-0000-4000-8000-000000000001')->'placements'->0->'sale_price_cents') = 'null'::jsonb,'Designer placement sale price is null at the database boundary');
select ok((public.get_campaign_sale_detail('a1200000-0000-4000-8000-000000000001','a1400000-0000-4000-8000-000000000001')->'placements'->0->'confirmation_state') = 'null'::jsonb,'Designer receives no equivalent financial confirmation projection');
select ok((public.get_campaign_report_metrics('a1200000-0000-4000-8000-000000000001')->'estimated_revenue_cents') = 'null'::jsonb,'Designer report revenue projection is null');
select ok((public.get_campaign_report_metrics('a1200000-0000-4000-8000-000000000001')->'estimated_cost_cents') = 'null'::jsonb,'Designer report cost projection is null');
reset role;

set local role authenticated;
set local "request.jwt.claim.sub"='a1100000-0000-4000-8000-000000000001';
select is((public.get_campaign_sale_detail('a1200000-0000-4000-8000-000000000001','a1400000-0000-4000-8000-000000000001')->'campaign'->>'standard_slot_price_cents')::bigint,33333::bigint,'Owner retains campaign pricing');
select is((public.get_campaign_sale_detail('a1200000-0000-4000-8000-000000000001','a1400000-0000-4000-8000-000000000001')->'campaign'->>'estimated_printing_cost_cents')::bigint,11111::bigint,'Owner retains printing cost');
select is((public.get_campaign_sale_detail('a1200000-0000-4000-8000-000000000001','a1400000-0000-4000-8000-000000000001')->'placements'->0->>'sale_price_cents')::bigint,33333::bigint,'Owner retains placement price');
select is((select count(*) from public.campaigns where organization_id='a1200000-0000-4000-8000-000000000002'),0::bigint,'multi-membership user cannot directly read a non-selected campaign');
select is((select count(*) from public.campaign_slots where organization_id='a1200000-0000-4000-8000-000000000002'),0::bigint,'multi-membership user cannot directly read non-selected slots');
select ok(not public.has_selected_org_role('a1200000-0000-4000-8000-000000000002',array['owner']::public.organization_role[]),'campaign role helper denies a non-selected active Membership');
select throws_ok($$select public.get_campaign_sale_detail('a1200000-0000-4000-8000-000000000002','a1400000-0000-4000-8000-000000000002')$$,'42501','NOT_AUTHORIZED','campaign detail denies the non-selected active Organization');
select throws_ok($$select public.get_campaign_edit_context('a1200000-0000-4000-8000-000000000002','a1400000-0000-4000-8000-000000000002')$$,'42501','NOT_AUTHORIZED','campaign edit denies the non-selected active Organization');
select throws_ok($$select public.get_campaign_report_metrics('a1200000-0000-4000-8000-000000000002')$$,'42501','NOT_AUTHORIZED','campaign reports deny the non-selected active Organization');
select throws_ok($$select * from public.get_campaign_placement_context('a1200000-0000-4000-8000-000000000002','a1400000-0000-4000-8000-000000000002')$$,'42501','NOT_AUTHORIZED','older campaign placement read denies the non-selected active Organization');
select throws_ok($$select public.create_campaign_with_slots('a1200000-0000-4000-8000-000000000002','{}'::json)$$,'42501','NOT_AUTHORIZED','older campaign creation denies the non-selected active Organization');
select throws_ok($$select * from public.reserve_campaign_slot('a1200000-0000-4000-8000-000000000002','a1500000-0000-4000-8000-000000000002','a1600000-0000-4000-8000-000000000001',66666)$$,'42501','NOT_AUTHORIZED','older reservation denies the non-selected active Organization');
select throws_ok($$select * from public.confirm_reserved_placement('a1200000-0000-4000-8000-000000000002','a1800000-0000-4000-8000-000000000001','a1900000-0000-4000-8000-000000000001')$$,'42501','PLACEMENT_CONFIRMATION_TRUSTED_CONTEXT_INVALID','confirmation denies the non-selected active Organization');
reset role;

set local role authenticated;
set local "request.jwt.claim.sub"='a1100000-0000-4000-8000-000000000003';
select is((public.get_campaign_sale_detail('a1200000-0000-4000-8000-000000000001','a1400000-0000-4000-8000-000000000001')->'campaign'->>'estimated_postage_cost_cents')::bigint,22222::bigint,'Finance retains campaign costs');
select is((public.get_campaign_report_metrics('a1200000-0000-4000-8000-000000000001')->>'estimated_revenue_cents')::bigint,33333::bigint,'Finance retains report revenue');
select is((public.get_campaign_report_metrics('a1200000-0000-4000-8000-000000000001')->>'estimated_cost_cents')::bigint,33333::bigint,'Finance retains report costs');
reset role;

select * from finish();
rollback;

begin;
create extension if not exists pgtap with schema extensions;
select plan(72);

select has_function('public','get_campaign_reservation_opportunities',array['uuid','uuid'],'reservation Opportunity read exists');
select has_function('public','resolve_renewal_campaign_navigation',array['uuid','text'],'reserved renewal Campaign resolver exists');
select has_function('public','reserve_campaign_slot',array['uuid','uuid','uuid','bigint'],'general reservation signature remains');
select has_function('public','reserve_campaign_slot',array['uuid','uuid','text','bigint','text','uuid'],'selected Opportunity reservation exists');
select has_table('public','reservation_opportunity_operations','selected reservation replay ledger exists');
select table_privs_are('public','reservation_opportunity_operations','authenticated',array[]::text[],'authenticated cannot read reservation replay evidence');
select has_trigger('public','placements','placements_enforce_one_active_renewal','renewal Placement uniqueness backstop exists');
select has_function('public','get_campaign_sale_detail_unredacted_legacy',array['uuid','uuid'],'private legacy sale projection exists');
select function_privs_are('public','get_campaign_sale_detail_unredacted_legacy',array['uuid','uuid'],'authenticated',array[]::text[],'authenticated cannot bypass Campaign cost redaction');
select ok(not has_function_privilege('public','public.get_campaign_sale_detail_unredacted_legacy(uuid,uuid)','EXECUTE'),'PUBLIC cannot bypass Campaign cost redaction');
select ok(not has_function_privilege('anon','public.get_campaign_sale_detail_unredacted_legacy(uuid,uuid)','EXECUTE'),'anon cannot bypass Campaign cost redaction');
select ok(not has_function_privilege('service_role','public.get_campaign_sale_detail_unredacted_legacy(uuid,uuid)','EXECUTE'),'service role cannot bypass Campaign cost redaction');
select is_definer('public','get_campaign_reservation_opportunities',array['uuid','uuid'],'reservation Opportunity read is secured definer');
select is_definer('public','reserve_campaign_slot',array['uuid','uuid','text','bigint','text','uuid'],'selected reservation is secured definer');
select is_definer('public','reserve_campaign_slot_authoritative',array['uuid','uuid','uuid','bigint','text','uuid'],'private reservation core is secured definer');
select is((select proconfig from pg_proc where oid='public.get_campaign_reservation_opportunities(uuid,uuid)'::regprocedure),array['search_path=""']::text[],'read has empty search path');
select is((select proconfig from pg_proc where oid='public.reserve_campaign_slot(uuid,uuid,text,bigint,text,uuid)'::regprocedure),array['search_path=""']::text[],'selected reservation has empty search path');
select ok(not has_function_privilege('public','public.get_campaign_reservation_opportunities(uuid,uuid)','EXECUTE'),'PUBLIC cannot read reservation Opportunities');
select ok(not has_function_privilege('anon','public.get_campaign_reservation_opportunities(uuid,uuid)','EXECUTE'),'anon cannot read reservation Opportunities');
select ok(has_function_privilege('authenticated','public.get_campaign_reservation_opportunities(uuid,uuid)','EXECUTE'),'authenticated may invoke the role-scoped read');
select ok(not has_function_privilege('public','public.reserve_campaign_slot(uuid,uuid,text,bigint,text,uuid)','EXECUTE'),'PUBLIC cannot reserve with an Opportunity');
select ok(not has_function_privilege('anon','public.reserve_campaign_slot(uuid,uuid,text,bigint,text,uuid)','EXECUTE'),'anon cannot reserve with an Opportunity');
select ok(has_function_privilege('authenticated','public.reserve_campaign_slot(uuid,uuid,text,bigint,text,uuid)','EXECUTE'),'authenticated may invoke selected reservation');
select ok(not has_function_privilege('service_role','public.reserve_campaign_slot(uuid,uuid,text,bigint,text,uuid)','EXECUTE'),'service role cannot invoke selected reservation');
select ok(not has_function_privilege('authenticated','public.reserve_campaign_slot_authoritative(uuid,uuid,uuid,bigint,text,uuid)','EXECUTE'),'authenticated cannot bypass the wrappers');
select ok(not has_function_privilege('public','public.resolve_renewal_campaign_navigation(uuid,text)','EXECUTE'),'PUBLIC cannot resolve renewal Campaign navigation');
select ok(has_function_privilege('authenticated','public.resolve_renewal_campaign_navigation(uuid,text)','EXECUTE'),'authenticated may invoke the role-scoped renewal Campaign resolver');
select ok(not has_function_privilege('service_role','public.resolve_renewal_campaign_navigation(uuid,text)','EXECUTE'),'service role cannot resolve renewal Campaign navigation');

insert into auth.users(id,instance_id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) values
  ('e1100000-0000-4000-8000-000000000001','00000000-0000-0000-0000-000000000000','authenticated','authenticated','link-owner@example.test','x','{}','{}',now(),now()),
  ('e1100000-0000-4000-8000-000000000002','00000000-0000-0000-0000-000000000000','authenticated','authenticated','link-manager@example.test','x','{}','{}',now(),now()),
  ('e1100000-0000-4000-8000-000000000003','00000000-0000-0000-0000-000000000000','authenticated','authenticated','link-sales@example.test','x','{}','{}',now(),now()),
  ('e1100000-0000-4000-8000-000000000004','00000000-0000-0000-0000-000000000000','authenticated','authenticated','link-designer@example.test','x','{}','{}',now(),now()),
  ('e1100000-0000-4000-8000-000000000005','00000000-0000-0000-0000-000000000000','authenticated','authenticated','link-foreign@example.test','x','{}','{}',now(),now());
insert into public.organizations(id,name,timezone) values
  ('e1200000-0000-4000-8000-000000000001','Linkage Org','America/New_York'),
  ('e1200000-0000-4000-8000-000000000002','Foreign Linkage Org','America/New_York');
insert into public.profiles(id,display_name,normalized_email,active_organization_id) values
  ('e1100000-0000-4000-8000-000000000001','Link Owner','link-owner@example.test','e1200000-0000-4000-8000-000000000001'),
  ('e1100000-0000-4000-8000-000000000002','Link Manager','link-manager@example.test','e1200000-0000-4000-8000-000000000001'),
  ('e1100000-0000-4000-8000-000000000003','Link Sales','link-sales@example.test','e1200000-0000-4000-8000-000000000001'),
  ('e1100000-0000-4000-8000-000000000004','Link Designer','link-designer@example.test','e1200000-0000-4000-8000-000000000001'),
  ('e1100000-0000-4000-8000-000000000005','Foreign Owner','link-foreign@example.test','e1200000-0000-4000-8000-000000000002');
insert into public.organization_memberships(id,organization_id,user_id,role) values
  ('e1300000-0000-4000-8000-000000000001','e1200000-0000-4000-8000-000000000001','e1100000-0000-4000-8000-000000000001','owner'),
  ('e1300000-0000-4000-8000-000000000002','e1200000-0000-4000-8000-000000000001','e1100000-0000-4000-8000-000000000002','sales_manager'),
  ('e1300000-0000-4000-8000-000000000003','e1200000-0000-4000-8000-000000000001','e1100000-0000-4000-8000-000000000003','salesperson'),
  ('e1300000-0000-4000-8000-000000000004','e1200000-0000-4000-8000-000000000001','e1100000-0000-4000-8000-000000000004','designer'),
  ('e1300000-0000-4000-8000-000000000005','e1200000-0000-4000-8000-000000000002','e1100000-0000-4000-8000-000000000005','owner');
insert into public.advertisers(id,organization_id,name,normalized_name,category) values
  ('e1400000-0000-4000-8000-000000000001','e1200000-0000-4000-8000-000000000001','Renewal Dental','renewal dental linkage','Dental'),
  ('e1400000-0000-4000-8000-000000000002','e1200000-0000-4000-8000-000000000001','General Bakery','general bakery linkage','Bakery'),
  ('e1400000-0000-4000-8000-000000000003','e1200000-0000-4000-8000-000000000002','Foreign Bakery','foreign bakery linkage','Bakery')
on conflict (organization_id,id) do nothing;
insert into public.campaigns(id,organization_id,name,territory,product_type,currency,publication_date,sales_deadline,artwork_deadline,proof_deadline,print_deadline,mailing_quantity,estimated_printing_cost_cents,estimated_postage_cost_cents,configured_slot_count,standard_slot_price_cents,status) values
  ('e1500000-0000-4000-8000-000000000001','e1200000-0000-4000-8000-000000000001','Completed Source','Metro','Postcard','USD','2026-08-10','2026-08-01','2026-08-02','2026-08-03','2026-08-04',1000,0,0,1,10000,'completed'),
  ('e1500000-0000-4000-8000-000000000002','e1200000-0000-4000-8000-000000000001','Selling Target','Metro','Postcard','USD','2027-08-10','2027-08-01','2027-08-02','2027-08-03','2027-08-04',1000,0,0,5,10000,'selling'),
  ('e1500000-0000-4000-8000-000000000003','e1200000-0000-4000-8000-000000000001','Second Target','Metro','Postcard','USD','2027-09-10','2027-09-01','2027-09-02','2027-09-03','2027-09-04',1000,0,0,1,10000,'selling');
insert into public.campaign_slots(id,organization_id,campaign_id,identifier,side_or_section,status,standard_price_cents,currency) values
  ('e1600000-0000-4000-8000-000000000001','e1200000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000001','Source','Front','sold',10000,'USD'),
  ('e1600000-0000-4000-8000-000000000002','e1200000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000002','Target 1','Front','available',10000,'USD'),
  ('e1600000-0000-4000-8000-000000000003','e1200000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000002','Target 2','Front','available',10000,'USD'),
  ('e1600000-0000-4000-8000-000000000004','e1200000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000002','Target 3','Front','available',10000,'USD'),
  ('e1600000-0000-4000-8000-000000000005','e1200000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000002','Target 4','Front','available',10000,'USD'),
  ('e1600000-0000-4000-8000-000000000006','e1200000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000003','Second 1','Front','available',10000,'USD');
insert into public.opportunities(id,organization_id,advertiser_id,campaign_id,assigned_membership_id,stage,estimated_value_cents) values
  ('e1700000-0000-4000-8000-000000000001','e1200000-0000-4000-8000-000000000001','e1400000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000001','e1300000-0000-4000-8000-000000000003','won',10000);
insert into public.placements(id,organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency,category) values
  ('e1800000-0000-4000-8000-000000000001','e1200000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000001','e1600000-0000-4000-8000-000000000001','e1400000-0000-4000-8000-000000000001','e1700000-0000-4000-8000-000000000001','e1300000-0000-4000-8000-000000000003','completed',10000,'USD','Dental');
insert into public.placement_payment_requirements(organization_id,placement_id,advertiser_id,campaign_id,required_amount_cents,currency,requirement_basis,created_by_membership_id) values
  ('e1200000-0000-4000-8000-000000000001','e1800000-0000-4000-8000-000000000001','e1400000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000001',10000,'USD','full_sale_price','e1300000-0000-4000-8000-000000000001');
insert into public.opportunities(id,organization_id,advertiser_id,campaign_id,assigned_membership_id,stage,estimated_value_cents,next_follow_up_on,renewal_source_campaign_id,renewal_source_placement_id) values
  ('e1700000-0000-4000-8000-000000000002','e1200000-0000-4000-8000-000000000001','e1400000-0000-4000-8000-000000000001',null,'e1300000-0000-4000-8000-000000000003','renewal_due',null,current_date+7,'e1500000-0000-4000-8000-000000000001','e1800000-0000-4000-8000-000000000001'),
  ('e1700000-0000-4000-8000-000000000003','e1200000-0000-4000-8000-000000000001','e1400000-0000-4000-8000-000000000001',null,'e1300000-0000-4000-8000-000000000002','follow_up',15000,current_date+14,null,null),
  ('e1700000-0000-4000-8000-000000000004','e1200000-0000-4000-8000-000000000001','e1400000-0000-4000-8000-000000000001',null,'e1300000-0000-4000-8000-000000000003','interested',12000,current_date+14,null,null);

create temporary table linkage_keys(id uuid primary key,key text not null);
insert into linkage_keys values
  ('e1700000-0000-4000-8000-000000000002',public.command_center_key('e1200000-0000-4000-8000-000000000001','renewal_opportunity','e1700000-0000-4000-8000-000000000002')),
  ('e1700000-0000-4000-8000-000000000003',public.command_center_key('e1200000-0000-4000-8000-000000000001','renewal_opportunity','e1700000-0000-4000-8000-000000000003')),
  ('e1700000-0000-4000-8000-000000000004',public.command_center_key('e1200000-0000-4000-8000-000000000001','renewal_opportunity','e1700000-0000-4000-8000-000000000004'));
grant select on linkage_keys to authenticated;
-- Test-only privilege permits argument construction inside pgTAP's dynamic SQL;
-- the surrounding transaction rolls it back and production keeps the helper private.
grant execute on function public.command_center_key(uuid,text,text) to authenticated;

set local role authenticated;
select set_config('request.jwt.claim.sub','e1100000-0000-4000-8000-000000000001',true);
select is((select count(*) from public.get_campaign_reservation_opportunities('e1200000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000002')),3::bigint,'Owner sees every eligible active Opportunity');
select ok((public.get_campaign_sale_detail('e1200000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000002')#>>'{campaign,estimated_printing_cost_cents}') is not null,'Owner retains authorized Campaign cost context');
select results_eq($$select is_renewal,source_campaign_name,count(*)::bigint from public.get_campaign_reservation_opportunities('e1200000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000002') group by is_renewal,source_campaign_name order by is_renewal desc$$,$$values(true,'Completed Source'::text,1::bigint),(false,null::text,2::bigint)$$,'read distinguishes safe renewal context without history identifiers');
select ok((select bool_and(opportunity_key ~ '^cc1_[0-9a-f]{64}$' and advertiser_key ~ '^cc1_[0-9a-f]{64}$' and opportunity_key not like '%e1700000%' and advertiser_key not like '%e1400000%') from public.get_campaign_reservation_opportunities('e1200000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000002')),'Opportunity choices expose only opaque Opportunity and Advertiser keys');
select set_config('request.jwt.claim.sub','e1100000-0000-4000-8000-000000000002',true);
select is((select count(*) from public.get_campaign_reservation_opportunities('e1200000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000002')),3::bigint,'Sales Manager sees Organization reservation choices');
select ok((public.get_campaign_sale_detail('e1200000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000002')#>'{campaign,estimated_printing_cost_cents}')='null'::jsonb,'Sales Manager receives no Campaign cost input');
select set_config('request.jwt.claim.sub','e1100000-0000-4000-8000-000000000003',true);
select is((select count(*) from public.get_campaign_reservation_opportunities('e1200000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000002')),2::bigint,'Salesperson sees only personally assigned reservation choices');
select ok((public.get_campaign_sale_detail('e1200000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000002')#>'{campaign,estimated_postage_cost_cents}')='null'::jsonb and (public.get_campaign_sale_detail('e1200000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000002')#>>'{campaign,standard_slot_price_cents}')='10000','assigned Salesperson retains sale pricing but receives no Campaign cost input');
select set_config('request.jwt.claim.sub','e1100000-0000-4000-8000-000000000004',true);
select is((select count(*) from public.get_campaign_reservation_opportunities('e1200000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000002')),0::bigint,'Designer cannot access reservation choices');
select set_config('request.jwt.claim.sub','e1100000-0000-4000-8000-000000000005',true);
select throws_ok($$select * from public.get_campaign_reservation_opportunities('e1200000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000002')$$,'42501','NOT_AUTHORIZED','wrong selected Organization fails closed');
select set_config('request.jwt.claim.sub','e1100000-0000-4000-8000-000000000001',true);
select is((select count(*) from public.get_campaign_reservation_opportunities('e1200000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000001')),0::bigint,'non-selling Campaign exposes no reservation choices');

select lives_ok($$select * from public.reserve_campaign_slot('e1200000-0000-4000-8000-000000000001','e1600000-0000-4000-8000-000000000002','e1400000-0000-4000-8000-000000000002',10000)$$,'general no-context reservation remains available');
reset role;
select ok((select count(*)=1 from public.placements as placement join public.opportunities as opportunity on opportunity.organization_id=placement.organization_id and opportunity.id=placement.opportunity_id where placement.campaign_slot_id='e1600000-0000-4000-8000-000000000002' and placement.advertiser_id='e1400000-0000-4000-8000-000000000002' and placement.status='reserved' and opportunity.stage='reserved'),'general reservation still creates and links one reserved Opportunity');
select is((select count(*) from public.audit_events where event_type='opportunity.created'),1::bigint,'general reservation keeps one creation audit');

set local role authenticated;
select set_config('request.jwt.claim.sub','e1100000-0000-4000-8000-000000000001',true);
select throws_ok($$select * from public.reserve_campaign_slot('e1200000-0000-4000-8000-000000000001','e1600000-0000-4000-8000-000000000003','e1400000-0000-4000-8000-000000000001',10000)$$,'55000','RESERVATION_OPPORTUNITY_REQUIRED','active Opportunities require selection');
reset role;
select is((select status from public.campaign_slots where id='e1600000-0000-4000-8000-000000000003'),'available'::public.slot_status,'missing selection creates no slot residue');
set local role authenticated;
select set_config('request.jwt.claim.sub','e1100000-0000-4000-8000-000000000001',true);
select lives_ok($$select * from public.reserve_campaign_slot('e1200000-0000-4000-8000-000000000001','e1600000-0000-4000-8000-000000000003',public.command_center_key('e1200000-0000-4000-8000-000000000001','reservation_advertiser','e1400000-0000-4000-8000-000000000001'),12500,(select key from linkage_keys where id='e1700000-0000-4000-8000-000000000002'),'e1900000-0000-4000-8000-000000000001')$$,'explicit renewal Opportunity reservation succeeds');
reset role;
select ok((select stage='reserved' and campaign_id='e1500000-0000-4000-8000-000000000002' and estimated_value_cents=12500 and renewal_source_campaign_id='e1500000-0000-4000-8000-000000000001' and renewal_source_placement_id='e1800000-0000-4000-8000-000000000001' from public.opportunities where id='e1700000-0000-4000-8000-000000000002'),'selected renewal Opportunity advances while immutable lineage remains');
select ok((select opportunity_id='e1700000-0000-4000-8000-000000000002' and assigned_membership_id='e1300000-0000-4000-8000-000000000003' and sale_price_cents=12500 from public.placements where campaign_slot_id='e1600000-0000-4000-8000-000000000003'),'Placement links exactly the selected Opportunity and its active assignment');
select ok((select count(*)=2 and bool_and(campaign_id is null) and bool_and(
  (id='e1700000-0000-4000-8000-000000000003' and stage='follow_up' and estimated_value_cents=15000)
  or (id='e1700000-0000-4000-8000-000000000004' and stage='interested' and estimated_value_cents=12000)
) from public.opportunities where id in ('e1700000-0000-4000-8000-000000000003','e1700000-0000-4000-8000-000000000004')),'unselected Opportunities remain byte-for-byte at their prior pipeline state');
select ok((select status='completed' from public.campaigns where id='e1500000-0000-4000-8000-000000000001') and (select status='completed' from public.placements where id='e1800000-0000-4000-8000-000000000001'),'source Campaign and Placement remain terminal');
select ok((select count(*)=1 from public.placement_payment_requirements where placement_id='e1800000-0000-4000-8000-000000000001') and not exists(select 1 from public.placement_payment_requirements where placement_id in (select id from public.placements where campaign_slot_id='e1600000-0000-4000-8000-000000000003')),'prior payment evidence remains isolated from the renewal Placement');
select ok(not exists(select 1 from public.artwork_packages where placement_id in (select id from public.placements where campaign_slot_id='e1600000-0000-4000-8000-000000000003')) and not exists(select 1 from public.placement_confirmations where placement_id in (select id from public.placements where campaign_slot_id='e1600000-0000-4000-8000-000000000003')),'reservation copies no Artwork or sale-confirmation evidence');
select is((select count(*) from public.audit_events where entity_id='e1700000-0000-4000-8000-000000000002' and event_type='opportunity.status_changed' and details->>'old_status'='renewal_due' and details->>'new_status'='reserved'),1::bigint,'selected Opportunity transition is audited once');
select is((select count(*) from public.audit_events where event_type='opportunity.created'),1::bigint,'selected reservation does not invent another Opportunity creation');
select is((select count(*) from public.reservation_opportunity_operations),1::bigint,'selected reservation records one private replay result');
select throws_ok($$update public.reservation_opportunity_operations set sale_price_cents=1$$,'55000','RESERVATION_OPERATION_IMMUTABLE','reservation replay evidence is immutable');
select throws_ok($$insert into public.placements(organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency,category) values('e1200000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000002','e1600000-0000-4000-8000-000000000004','e1400000-0000-4000-8000-000000000001','e1700000-0000-4000-8000-000000000002','e1300000-0000-4000-8000-000000000003','reserved',12500,'USD','Dental')$$,'23505',null,'database prevents duplicate active Placement evidence for one Opportunity');
set local role authenticated;
select set_config('request.jwt.claim.sub','e1100000-0000-4000-8000-000000000001',true);
select is((select replayed from public.reserve_campaign_slot('e1200000-0000-4000-8000-000000000001','e1600000-0000-4000-8000-000000000003',public.command_center_key('e1200000-0000-4000-8000-000000000001','reservation_advertiser','e1400000-0000-4000-8000-000000000001'),12500,(select key from linkage_keys where id='e1700000-0000-4000-8000-000000000002'),'e1900000-0000-4000-8000-000000000001')),true,'exact selected reservation replay returns the historical success');
select throws_ok($$select * from public.reserve_campaign_slot('e1200000-0000-4000-8000-000000000001','e1600000-0000-4000-8000-000000000003',public.command_center_key('e1200000-0000-4000-8000-000000000001','reservation_advertiser','e1400000-0000-4000-8000-000000000001'),12501,(select key from linkage_keys where id='e1700000-0000-4000-8000-000000000002'),'e1900000-0000-4000-8000-000000000001')$$,'55000','RESERVATION_OPERATION_CONFLICT','changed selected reservation replay conflicts');
select set_config('request.jwt.claim.sub','e1100000-0000-4000-8000-000000000003',true);
select throws_ok($$select * from public.reserve_campaign_slot('e1200000-0000-4000-8000-000000000001','e1600000-0000-4000-8000-000000000003',public.command_center_key('e1200000-0000-4000-8000-000000000001','reservation_advertiser','e1400000-0000-4000-8000-000000000001'),12500,(select key from linkage_keys where id='e1700000-0000-4000-8000-000000000002'),'e1900000-0000-4000-8000-000000000001')$$,'42501','NOT_AUTHORIZED','Salesperson cannot replay a reservation performed by another actor');
select set_config('request.jwt.claim.sub','e1100000-0000-4000-8000-000000000001',true);
select throws_ok($$select * from public.reserve_campaign_slot('e1200000-0000-4000-8000-000000000001','e1600000-0000-4000-8000-000000000004',public.command_center_key('e1200000-0000-4000-8000-000000000001','reservation_advertiser','e1400000-0000-4000-8000-000000000001'),12500,(select key from linkage_keys where id='e1700000-0000-4000-8000-000000000002'),'e1900000-0000-4000-8000-000000000002')$$,'55000','RESERVATION_OPPORTUNITY_STALE','already-reserved Opportunity is stale');
reset role;
select is((select status from public.campaign_slots where id='e1600000-0000-4000-8000-000000000004'),'available'::public.slot_status,'stale Opportunity creates no Placement residue');
set local role authenticated;
select set_config('request.jwt.claim.sub','e1100000-0000-4000-8000-000000000001',true);
select throws_ok($$select * from public.reserve_campaign_slot('e1200000-0000-4000-8000-000000000001','e1600000-0000-4000-8000-000000000004',public.command_center_key('e1200000-0000-4000-8000-000000000001','reservation_advertiser','e1400000-0000-4000-8000-000000000002'),12500,(select key from linkage_keys where id='e1700000-0000-4000-8000-000000000003'),'e1900000-0000-4000-8000-000000000003')$$,'55000','RESERVATION_OPPORTUNITY_STALE','advertiser mismatch fails closed');
reset role;
select is((select status from public.campaign_slots where id='e1600000-0000-4000-8000-000000000004'),'available'::public.slot_status,'mismatched selection creates no residue');
set local role authenticated;
select set_config('request.jwt.claim.sub','e1100000-0000-4000-8000-000000000003',true);
select lives_ok($$select * from public.reserve_campaign_slot('e1200000-0000-4000-8000-000000000001','e1600000-0000-4000-8000-000000000005',public.command_center_key('e1200000-0000-4000-8000-000000000001','reservation_advertiser','e1400000-0000-4000-8000-000000000001'),12000,(select key from linkage_keys where id='e1700000-0000-4000-8000-000000000004'),'e1900000-0000-4000-8000-000000000005')$$,'assigned Salesperson can perform a selected reservation');
select is((select replayed from public.reserve_campaign_slot('e1200000-0000-4000-8000-000000000001','e1600000-0000-4000-8000-000000000005',public.command_center_key('e1200000-0000-4000-8000-000000000001','reservation_advertiser','e1400000-0000-4000-8000-000000000001'),12000,(select key from linkage_keys where id='e1700000-0000-4000-8000-000000000004'),'e1900000-0000-4000-8000-000000000005')),true,'Salesperson can exactly replay their own selected reservation');
reset role;
update public.organization_memberships set status='archived' where id='e1300000-0000-4000-8000-000000000002';
set local role authenticated;
select set_config('request.jwt.claim.sub','e1100000-0000-4000-8000-000000000001',true);
select throws_ok($$select * from public.reserve_campaign_slot('e1200000-0000-4000-8000-000000000001','e1600000-0000-4000-8000-000000000004',public.command_center_key('e1200000-0000-4000-8000-000000000001','reservation_advertiser','e1400000-0000-4000-8000-000000000001'),12000,(select key from linkage_keys where id='e1700000-0000-4000-8000-000000000003'),'e1900000-0000-4000-8000-000000000004')$$,'55000','RESERVATION_OPPORTUNITY_STALE','inactive Opportunity assignment fails authoritative revalidation');
reset role;
select is((select status from public.campaign_slots where id='e1600000-0000-4000-8000-000000000004'),'available'::public.slot_status,'inactive assignment creates no reservation residue');
set local role authenticated;
select set_config('request.jwt.claim.sub','e1100000-0000-4000-8000-000000000001',true);
select ok((select stage='reserved' and campaign_key ~ '^ccn1_[0-9a-f]{64}$' and (select campaign_id from public.resolve_renewal_campaign_navigation('e1200000-0000-4000-8000-000000000001',campaign_key))='e1500000-0000-4000-8000-000000000002' from public.get_active_renewal_opportunities('e1200000-0000-4000-8000-000000000001',100) where opportunity_key=(select key from linkage_keys where id='e1700000-0000-4000-8000-000000000002')),'Pipeline transitions selected renewal work to Reserved with one opaque resolvable continuation Campaign');
select is((select count(*) from public.get_campaign_renewal_candidates('e1200000-0000-4000-8000-000000000001',100)),0::bigint,'worked renewal remains suppressed from derived candidates');
select is((select count(*) from public.get_command_center_operational_attention('e1200000-0000-4000-8000-000000000001',100) where condition_code='campaign_renewal_candidate'),0::bigint,'worked renewal does not reappear in Command Center');
reset role;
select is((select count(*) from public.renewal_opportunity_operations),0::bigint,'reservation creates no false renewal-creation replay evidence');
select is((select count(*) from public.reservation_opportunity_operations),2::bigint,'replay and stale attempts leave exactly the two successful reservation operations');

select * from finish();
rollback;

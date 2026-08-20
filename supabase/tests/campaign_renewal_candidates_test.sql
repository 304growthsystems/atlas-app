begin;
create extension if not exists pgtap with schema extensions;
select plan(36);

select has_column('public','opportunities','next_follow_up_on','renewal follow-up date exists');
select has_column('public','opportunities','renewal_source_campaign_id','renewal Campaign lineage exists');
select has_column('public','opportunities','renewal_source_placement_id','renewal Placement lineage exists');
select has_table('public','renewal_opportunity_operations','renewal replay ledger exists');
select has_function('public','get_campaign_renewal_candidates',array['uuid','integer'],'candidate read RPC exists');
select has_function('public','get_active_renewal_opportunities',array['uuid','integer'],'renewal pipeline RPC exists');
select has_function('public','create_campaign_renewal_opportunity',array['uuid','text','uuid','date'],'renewal command RPC exists');
select function_privs_are('public','create_campaign_renewal_opportunity',array['uuid','text','uuid','date'],'authenticated',array['EXECUTE'],'authenticated alone executes renewal command');
select table_privs_are('public','renewal_opportunity_operations','authenticated',array[]::text[],'authenticated cannot read replay evidence directly');

insert into auth.users(id,instance_id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) values
  ('f1000000-0000-4000-8000-000000000001','00000000-0000-0000-0000-000000000000','authenticated','authenticated','renewal-owner@example.test','x','{}','{}',now(),now()),
  ('f1000000-0000-4000-8000-000000000002','00000000-0000-0000-0000-000000000000','authenticated','authenticated','renewal-manager@example.test','x','{}','{}',now(),now()),
  ('f1000000-0000-4000-8000-000000000003','00000000-0000-0000-0000-000000000000','authenticated','authenticated','renewal-sales@example.test','x','{}','{}',now(),now()),
  ('f1000000-0000-4000-8000-000000000004','00000000-0000-0000-0000-000000000000','authenticated','authenticated','other-sales@example.test','x','{}','{}',now(),now()),
  ('f1000000-0000-4000-8000-000000000005','00000000-0000-0000-0000-000000000000','authenticated','authenticated','renewal-designer@example.test','x','{}','{}',now(),now()),
  ('f1000000-0000-4000-8000-000000000006','00000000-0000-0000-0000-000000000000','authenticated','authenticated','renewal-finance@example.test','x','{}','{}',now(),now()),
  ('f1000000-0000-4000-8000-000000000007','00000000-0000-0000-0000-000000000000','authenticated','authenticated','foreign-owner@example.test','x','{}','{}',now(),now());

insert into public.organizations(id,name,timezone) values
  ('f2000000-0000-4000-8000-000000000001','Renewal Org','America/New_York'),
  ('f2000000-0000-4000-8000-000000000002','Foreign Renewal Org','America/New_York');
insert into public.profiles(id,display_name,normalized_email,active_organization_id) values
  ('f1000000-0000-4000-8000-000000000001','Renewal Owner','renewal-owner@example.test','f2000000-0000-4000-8000-000000000001'),
  ('f1000000-0000-4000-8000-000000000002','Renewal Manager','renewal-manager@example.test','f2000000-0000-4000-8000-000000000001'),
  ('f1000000-0000-4000-8000-000000000003','Renewal Sales','renewal-sales@example.test','f2000000-0000-4000-8000-000000000001'),
  ('f1000000-0000-4000-8000-000000000004','Other Sales','other-sales@example.test','f2000000-0000-4000-8000-000000000001'),
  ('f1000000-0000-4000-8000-000000000005','Renewal Designer','renewal-designer@example.test','f2000000-0000-4000-8000-000000000001'),
  ('f1000000-0000-4000-8000-000000000006','Renewal Finance','renewal-finance@example.test','f2000000-0000-4000-8000-000000000001'),
  ('f1000000-0000-4000-8000-000000000007','Foreign Owner','foreign-owner@example.test','f2000000-0000-4000-8000-000000000002');
insert into public.organization_memberships(id,organization_id,user_id,role) values
  ('f3000000-0000-4000-8000-000000000001','f2000000-0000-4000-8000-000000000001','f1000000-0000-4000-8000-000000000001','owner'),
  ('f3000000-0000-4000-8000-000000000002','f2000000-0000-4000-8000-000000000001','f1000000-0000-4000-8000-000000000002','sales_manager'),
  ('f3000000-0000-4000-8000-000000000003','f2000000-0000-4000-8000-000000000001','f1000000-0000-4000-8000-000000000003','salesperson'),
  ('f3000000-0000-4000-8000-000000000004','f2000000-0000-4000-8000-000000000001','f1000000-0000-4000-8000-000000000004','salesperson'),
  ('f3000000-0000-4000-8000-000000000005','f2000000-0000-4000-8000-000000000001','f1000000-0000-4000-8000-000000000005','designer'),
  ('f3000000-0000-4000-8000-000000000006','f2000000-0000-4000-8000-000000000001','f1000000-0000-4000-8000-000000000006','finance'),
  ('f3000000-0000-4000-8000-000000000007','f2000000-0000-4000-8000-000000000002','f1000000-0000-4000-8000-000000000007','owner');

insert into public.advertisers(id,organization_id,name,normalized_name,category) values
  ('f4000000-0000-4000-8000-000000000001','f2000000-0000-4000-8000-000000000001','Renewal Dental','renewal dental','Dental'),
  ('f4000000-0000-4000-8000-000000000002','f2000000-0000-4000-8000-000000000002','Foreign Dental','foreign dental','Dental');
insert into public.campaigns(id,organization_id,name,territory,product_type,currency,publication_date,sales_deadline,artwork_deadline,proof_deadline,print_deadline,mailing_quantity,estimated_printing_cost_cents,estimated_postage_cost_cents,configured_slot_count,standard_slot_price_cents,status) values
  ('f5000000-0000-4000-8000-000000000001','f2000000-0000-4000-8000-000000000001','Completed Postcard','Metro','Postcard','USD','2026-08-10','2026-08-01','2026-08-02','2026-08-03','2026-08-04',1000,0,0,1,10000,'completed'),
  ('f5000000-0000-4000-8000-000000000002','f2000000-0000-4000-8000-000000000002','Foreign Completed','Metro','Postcard','USD','2026-08-10','2026-08-01','2026-08-02','2026-08-03','2026-08-04',1000,0,0,1,10000,'completed');
insert into public.campaign_slots(id,organization_id,campaign_id,identifier,side_or_section,status,standard_price_cents,currency) values
  ('f6000000-0000-4000-8000-000000000001','f2000000-0000-4000-8000-000000000001','f5000000-0000-4000-8000-000000000001','Slot 1','Front','sold',10000,'USD'),
  ('f6000000-0000-4000-8000-000000000002','f2000000-0000-4000-8000-000000000002','f5000000-0000-4000-8000-000000000002','Slot 1','Front','sold',10000,'USD');
insert into public.opportunities(id,organization_id,advertiser_id,campaign_id,assigned_membership_id,stage,estimated_value_cents) values
  ('f7000000-0000-4000-8000-000000000001','f2000000-0000-4000-8000-000000000001','f4000000-0000-4000-8000-000000000001','f5000000-0000-4000-8000-000000000001','f3000000-0000-4000-8000-000000000003','won',10000),
  ('f7000000-0000-4000-8000-000000000002','f2000000-0000-4000-8000-000000000002','f4000000-0000-4000-8000-000000000002','f5000000-0000-4000-8000-000000000002','f3000000-0000-4000-8000-000000000007','won',10000);
insert into public.placements(id,organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency,category) values
  ('f8000000-0000-4000-8000-000000000001','f2000000-0000-4000-8000-000000000001','f5000000-0000-4000-8000-000000000001','f6000000-0000-4000-8000-000000000001','f4000000-0000-4000-8000-000000000001','f7000000-0000-4000-8000-000000000001','f3000000-0000-4000-8000-000000000003','completed',10000,'USD','Dental'),
  ('f8000000-0000-4000-8000-000000000002','f2000000-0000-4000-8000-000000000002','f5000000-0000-4000-8000-000000000002','f6000000-0000-4000-8000-000000000002','f4000000-0000-4000-8000-000000000002','f7000000-0000-4000-8000-000000000002','f3000000-0000-4000-8000-000000000007','completed',10000,'USD','Dental');
insert into public.placement_payment_requirements(
  organization_id,placement_id,advertiser_id,campaign_id,
  required_amount_cents,currency,requirement_basis,created_by_membership_id
) values(
  'f2000000-0000-4000-8000-000000000001','f8000000-0000-4000-8000-000000000001',
  'f4000000-0000-4000-8000-000000000001','f5000000-0000-4000-8000-000000000001',
  10000,'USD','full_sale_price','f3000000-0000-4000-8000-000000000001'
);

create temporary table renewal_keys(candidate_key text primary key);
insert into renewal_keys values(public.command_center_navigation_key('f2000000-0000-4000-8000-000000000001','renewal_candidate','f8000000-0000-4000-8000-000000000001'));
grant select on renewal_keys to authenticated;

set local role authenticated;
select set_config('request.jwt.claim.sub','f1000000-0000-4000-8000-000000000001',true);
select is((select count(*) from public.get_campaign_renewal_candidates('f2000000-0000-4000-8000-000000000001',100)),1::bigint,'Owner sees one completed-history candidate');
select results_eq($$select advertiser_name,source_campaign_name,suggested_owner_name,queue_scope,has_outstanding_receivable,can_create from public.get_campaign_renewal_candidates('f2000000-0000-4000-8000-000000000001',100)$$,$$values('Renewal Dental'::text,'Completed Postcard'::text,'Renewal Sales'::text,'organization'::text,true,true)$$,'candidate context is useful and receivable is coarse/separate');
select ok((select candidate_key ~ '^ccn1_[0-9a-f]{64}$' from public.get_campaign_renewal_candidates('f2000000-0000-4000-8000-000000000001',100)),'candidate key is opaque');
select is((select count(*) from public.get_command_center_operational_attention('f2000000-0000-4000-8000-000000000001',100) where condition_code='campaign_renewal_candidate'),1::bigint,'candidate appears in Command Center');
select results_eq($$select kind,severity,subject_type,action_code,display_title,display_detail,context_label from public.get_command_center_operational_attention('f2000000-0000-4000-8000-000000000001',100) where condition_code='campaign_renewal_candidate'$$,$$values('sales'::text,'action_required'::text,'placement'::text,'renewal_opportunity_create'::text,'Renewal follow-up available'::text,'Completed campaign history is ready for deliberate sales follow-up.'::text,'Renewal Dental'::text)$$,'Command Center candidate is safe and actionable');

select set_config('request.jwt.claim.sub','f1000000-0000-4000-8000-000000000003',true);
select is((select queue_scope from public.get_campaign_renewal_candidates('f2000000-0000-4000-8000-000000000001',100)),'personal'::text,'assigned Salesperson sees personal candidate');
select set_config('request.jwt.claim.sub','f1000000-0000-4000-8000-000000000004',true);
select is((select count(*) from public.get_campaign_renewal_candidates('f2000000-0000-4000-8000-000000000001',100)),0::bigint,'unassigned Salesperson sees no candidate');
select set_config('request.jwt.claim.sub','f1000000-0000-4000-8000-000000000005',true);
select is((select count(*) from public.get_campaign_renewal_candidates('f2000000-0000-4000-8000-000000000001',100)),0::bigint,'Designer sees no renewal candidate');
select set_config('request.jwt.claim.sub','f1000000-0000-4000-8000-000000000006',true);
select is((select count(*) from public.get_campaign_renewal_candidates('f2000000-0000-4000-8000-000000000001',100)),0::bigint,'Finance sees no renewal candidate');
select set_config('request.jwt.claim.sub','f1000000-0000-4000-8000-000000000007',true);
select throws_ok($$select * from public.get_campaign_renewal_candidates('f2000000-0000-4000-8000-000000000001',100)$$,'42501','NOT_AUTHORIZED','wrong selected Organization fails closed');

select set_config('request.jwt.claim.sub','f1000000-0000-4000-8000-000000000001',true);
select throws_ok($$select * from public.create_campaign_renewal_opportunity('f2000000-0000-4000-8000-000000000001','ccn1_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa','f9000000-0000-4000-8000-000000000001',current_date+7)$$,'42501','NOT_AUTHORIZED','forged candidate key fails closed');
select throws_ok($$select * from public.create_campaign_renewal_opportunity('f2000000-0000-4000-8000-000000000001',(select candidate_key from renewal_keys),'f9000000-0000-4000-8000-000000000001',current_date-2)$$,'22023','RENEWAL_OPPORTUNITY_INVALID','past follow-up is rejected');
select lives_ok($$select * from public.create_campaign_renewal_opportunity('f2000000-0000-4000-8000-000000000001',(select candidate_key from renewal_keys),'f9000000-0000-4000-8000-000000000001',current_date+7)$$,'Owner creates renewal Opportunity');
reset role;
select ok((select stage='renewal_due' and campaign_id is null and next_follow_up_on=current_date+7 and renewal_source_campaign_id='f5000000-0000-4000-8000-000000000001' and renewal_source_placement_id='f8000000-0000-4000-8000-000000000001' and estimated_value_cents is null from public.opportunities where id not in ('f7000000-0000-4000-8000-000000000001','f7000000-0000-4000-8000-000000000002')),'new sale is isolated from prior Campaign and financial state');
select is((select count(*) from public.audit_events where event_type='opportunity.renewal_created'),1::bigint,'renewal activity is audited once');
select is((select count(*) from public.renewal_opportunity_operations),1::bigint,'one replay operation is recorded');
select is((select count(*) from public.get_campaign_renewal_candidates('f2000000-0000-4000-8000-000000000001',100)),0::bigint,'active renewal suppresses candidate');
select is((select count(*) from public.get_command_center_operational_attention('f2000000-0000-4000-8000-000000000001',100) where condition_code='campaign_renewal_candidate'),0::bigint,'active renewal resolves Command Center attention');
select results_eq($$select advertiser_name,source_campaign_name,stage,next_follow_up_on,assigned_owner_name,campaign_key from public.get_active_renewal_opportunities('f2000000-0000-4000-8000-000000000001',100)$$,$$values('Renewal Dental'::text,'Completed Postcard'::text,'renewal_due'::public.opportunity_stage,current_date+7,'Renewal Sales'::text,null::text)$$,'pipeline shows safe human-readable renewal context without a premature destination');
select is((select replayed from public.create_campaign_renewal_opportunity('f2000000-0000-4000-8000-000000000001',(select candidate_key from renewal_keys),'f9000000-0000-4000-8000-000000000001',current_date+7)),true,'exact command replay succeeds historically');
select is((select count(*) from public.audit_events where event_type='opportunity.renewal_created'),1::bigint,'exact replay does not duplicate audit');
select throws_ok($$select * from public.create_campaign_renewal_opportunity('f2000000-0000-4000-8000-000000000001',(select candidate_key from renewal_keys),'f9000000-0000-4000-8000-000000000001',current_date+8)$$,'55000','RENEWAL_OPERATION_CONFLICT','changed replay payload conflicts');
select throws_ok($$select * from public.create_campaign_renewal_opportunity('f2000000-0000-4000-8000-000000000001',(select candidate_key from renewal_keys),'f9000000-0000-4000-8000-000000000002',current_date+7)$$,'55000','RENEWAL_ALREADY_ACTIVE','different operation cannot duplicate active renewal');
select throws_ok($$update public.renewal_opportunity_operations set next_follow_up_on=current_date+9$$,'55000','RENEWAL_OPERATION_IMMUTABLE','replay evidence is immutable');
select throws_ok($$update public.opportunities set renewal_source_placement_id='f8000000-0000-4000-8000-000000000002' where renewal_source_placement_id is not null$$,'55000','RENEWAL_LINEAGE_IMMUTABLE','renewal source lineage is immutable');
select is((select status from public.campaigns where id='f5000000-0000-4000-8000-000000000001'),'completed'::public.campaign_status,'source Campaign remains completed');
select is((select status from public.placements where id='f8000000-0000-4000-8000-000000000001'),'completed'::public.placement_status,'source Placement remains completed');

reset role;
select * from finish();
rollback;

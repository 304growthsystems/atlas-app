begin;
create extension if not exists pgtap;

select plan(60);

select has_type('public','artwork_status','artwork status enum exists');
select is((select jsonb_agg(e.enumlabel::text order by e.enumsortorder) from pg_type t join pg_namespace n on n.oid=t.typnamespace join pg_enum e on e.enumtypid=t.oid where n.nspname='public' and t.typname='artwork_status'),'["not_requested","requested","received","revision_required","approved","print_ready"]'::jsonb,'artwork status enum values are exact and ordered');
select col_type_is('public','placements','artwork_status','artwork_status','placements artwork status type');
select col_not_null('public','placements','artwork_status','placements artwork status is required');
select col_has_default('public','placements','artwork_status','placements artwork status has a default');
select has_function('public','transition_artwork_status',array['uuid','uuid','artwork_status'],'artwork transition RPC exists');
select is_definer('public','transition_artwork_status',array['uuid','uuid','artwork_status'],'artwork transition RPC is secured definer');
select function_returns('public','transition_artwork_status',array['uuid','uuid','artwork_status'],'setof record','artwork transition RPC returns an authoritative record');
select function_privs_are('public','transition_artwork_status',array['uuid','uuid','artwork_status'],'anon',array[]::text[],'anon cannot execute artwork transition RPC');
select function_privs_are('public','transition_artwork_status',array['uuid','uuid','artwork_status'],'authenticated',array['EXECUTE'],'authenticated can execute artwork transition RPC');
select ok(not has_function_privilege('public','public.transition_artwork_status(uuid,uuid,artwork_status)','EXECUTE'),'PUBLIC cannot execute artwork transition RPC');

insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at) values
 ('12000000-0000-0000-0000-000000000001','owner@example.com','x','{}',now(),now()),
 ('12000000-0000-0000-0000-000000000002','designer@example.com','x','{}',now(),now()),
 ('12000000-0000-0000-0000-000000000003','salesperson@example.com','x','{}',now(),now()),
 ('12000000-0000-0000-0000-000000000004','finance@example.com','x','{}',now(),now()),
 ('12000000-0000-0000-0000-000000000005','other@example.com','x','{}',now(),now()),
 ('12000000-0000-0000-0000-000000000006','unassigned-salesperson@example.com','x','{}',now(),now()),
 ('12000000-0000-0000-0000-000000000007','other-salesperson@example.com','x','{}',now(),now()),
 ('12000000-0000-0000-0000-000000000008','administrator@example.com','x','{}',now(),now()),
 ('12000000-0000-0000-0000-000000000009','sales-manager@example.com','x','{}',now(),now()),
 ('12000000-0000-0000-0000-000000000010','opportunity-salesperson@example.com','x','{}',now(),now());
insert into public.organizations(id,name) values
 ('22000000-0000-0000-0000-000000000001','Atlas A'),
 ('22000000-0000-0000-0000-000000000002','Atlas B');
insert into public.organization_memberships(id,organization_id,user_id,role) values
 ('32000000-0000-0000-0000-000000000001','22000000-0000-0000-0000-000000000001','12000000-0000-0000-0000-000000000001','owner'),
 ('32000000-0000-0000-0000-000000000002','22000000-0000-0000-0000-000000000001','12000000-0000-0000-0000-000000000002','designer'),
 ('32000000-0000-0000-0000-000000000003','22000000-0000-0000-0000-000000000001','12000000-0000-0000-0000-000000000003','salesperson'),
 ('32000000-0000-0000-0000-000000000004','22000000-0000-0000-0000-000000000001','12000000-0000-0000-0000-000000000004','finance'),
 ('32000000-0000-0000-0000-000000000005','22000000-0000-0000-0000-000000000002','12000000-0000-0000-0000-000000000005','owner'),
 ('32000000-0000-0000-0000-000000000006','22000000-0000-0000-0000-000000000001','12000000-0000-0000-0000-000000000006','salesperson'),
 ('32000000-0000-0000-0000-000000000007','22000000-0000-0000-0000-000000000002','12000000-0000-0000-0000-000000000007','salesperson'),
 ('32000000-0000-0000-0000-000000000008','22000000-0000-0000-0000-000000000001','12000000-0000-0000-0000-000000000008','administrator'),
 ('32000000-0000-0000-0000-000000000009','22000000-0000-0000-0000-000000000001','12000000-0000-0000-0000-000000000009','sales_manager'),
 ('32000000-0000-0000-0000-000000000010','22000000-0000-0000-0000-000000000001','12000000-0000-0000-0000-000000000010','salesperson');
insert into public.profiles(id,normalized_email,active_organization_id) values
 ('12000000-0000-0000-0000-000000000001','owner@example.com','22000000-0000-0000-0000-000000000001'),
 ('12000000-0000-0000-0000-000000000002','designer@example.com','22000000-0000-0000-0000-000000000001'),
 ('12000000-0000-0000-0000-000000000003','salesperson@example.com','22000000-0000-0000-0000-000000000001'),
 ('12000000-0000-0000-0000-000000000004','finance@example.com','22000000-0000-0000-0000-000000000001'),
 ('12000000-0000-0000-0000-000000000005','other@example.com','22000000-0000-0000-0000-000000000002'),
 ('12000000-0000-0000-0000-000000000006','unassigned-salesperson@example.com','22000000-0000-0000-0000-000000000001'),
 ('12000000-0000-0000-0000-000000000007','other-salesperson@example.com','22000000-0000-0000-0000-000000000002'),
 ('12000000-0000-0000-0000-000000000008','administrator@example.com','22000000-0000-0000-0000-000000000001'),
 ('12000000-0000-0000-0000-000000000009','sales-manager@example.com','22000000-0000-0000-0000-000000000001'),
 ('12000000-0000-0000-0000-000000000010','opportunity-salesperson@example.com','22000000-0000-0000-0000-000000000001');
insert into public.advertisers(id,organization_id,name,normalized_name,category) values
 ('42000000-0000-0000-0000-000000000001','22000000-0000-0000-0000-000000000001','Alpha Dental','alpha dental','Dental'),
 ('42000000-0000-0000-0000-000000000002','22000000-0000-0000-0000-000000000002','Other Tenant','other tenant','Retail');
insert into public.campaigns(id,organization_id,name,territory,product_type,currency,publication_date,sales_deadline,artwork_deadline,proof_deadline,print_deadline,mailing_quantity,estimated_printing_cost_cents,estimated_postage_cost_cents,configured_slot_count,standard_slot_price_cents,category_exclusivity_enabled,status) values
 ('52000000-0000-0000-0000-000000000001','22000000-0000-0000-0000-000000000001','Artwork','A','Postcard','USD','2028-03-05','2028-03-01','2028-03-02','2028-03-03','2028-03-04',100,0,0,4,10000,false,'selling'),
 ('52000000-0000-0000-0000-000000000002','22000000-0000-0000-0000-000000000002','Other','B','Postcard','USD','2028-03-05','2028-03-01','2028-03-02','2028-03-03','2028-03-04',100,0,0,1,10000,false,'selling');
insert into public.campaign_slots(id,organization_id,campaign_id,identifier,side_or_section,status,standard_price_cents,currency) values
 ('62000000-0000-0000-0000-000000000001','22000000-0000-0000-0000-000000000001','52000000-0000-0000-0000-000000000001','Slot 1','Front','reserved',10000,'USD'),
 ('62000000-0000-0000-0000-000000000002','22000000-0000-0000-0000-000000000001','52000000-0000-0000-0000-000000000001','Slot 2','Back','reserved',10000,'USD'),
 ('62000000-0000-0000-0000-000000000003','22000000-0000-0000-0000-000000000001','52000000-0000-0000-0000-000000000001','Slot 3','Inside','reserved',10000,'USD'),
 ('62000000-0000-0000-0000-000000000004','22000000-0000-0000-0000-000000000001','52000000-0000-0000-0000-000000000001','Slot 4','Cover','reserved',10000,'USD'),
 ('62000000-0000-0000-0000-000000000005','22000000-0000-0000-0000-000000000002','52000000-0000-0000-0000-000000000002','Slot 1','Front','reserved',10000,'USD');
insert into public.opportunities(id,organization_id,advertiser_id,campaign_id,assigned_membership_id,stage) values
 ('72000000-0000-0000-0000-000000000001','22000000-0000-0000-0000-000000000001','42000000-0000-0000-0000-000000000001','52000000-0000-0000-0000-000000000001','32000000-0000-0000-0000-000000000010','reserved'),
 ('72000000-0000-0000-0000-000000000002','22000000-0000-0000-0000-000000000002','42000000-0000-0000-0000-000000000002','52000000-0000-0000-0000-000000000002','32000000-0000-0000-0000-000000000005','reserved');
insert into public.placements(id,organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency,category,artwork_status) values
 ('82000000-0000-0000-0000-000000000001','22000000-0000-0000-0000-000000000001','52000000-0000-0000-0000-000000000001','62000000-0000-0000-0000-000000000001','42000000-0000-0000-0000-000000000001','72000000-0000-0000-0000-000000000001','32000000-0000-0000-0000-000000000003','reserved',10000,'USD','Dental','requested'),
 ('82000000-0000-0000-0000-000000000002','22000000-0000-0000-0000-000000000001','52000000-0000-0000-0000-000000000001','62000000-0000-0000-0000-000000000002','42000000-0000-0000-0000-000000000001','72000000-0000-0000-0000-000000000001','32000000-0000-0000-0000-000000000003','reserved',10000,'USD','Dental','not_requested'),
 ('82000000-0000-0000-0000-000000000003','22000000-0000-0000-0000-000000000001','52000000-0000-0000-0000-000000000001','62000000-0000-0000-0000-000000000003','42000000-0000-0000-0000-000000000001','72000000-0000-0000-0000-000000000001','32000000-0000-0000-0000-000000000003','canceled',10000,'USD','Dental','requested'),
 ('82000000-0000-0000-0000-000000000004','22000000-0000-0000-0000-000000000001','52000000-0000-0000-0000-000000000001','62000000-0000-0000-0000-000000000004','42000000-0000-0000-0000-000000000001','72000000-0000-0000-0000-000000000001','32000000-0000-0000-0000-000000000003','reserved',10000,'USD','Dental','received'),
 ('82000000-0000-0000-0000-000000000005','22000000-0000-0000-0000-000000000002','52000000-0000-0000-0000-000000000002','62000000-0000-0000-0000-000000000005','42000000-0000-0000-0000-000000000002','72000000-0000-0000-0000-000000000002','32000000-0000-0000-0000-000000000005','reserved',10000,'USD','Retail','requested');
insert into public.campaign_slots(id,organization_id,campaign_id,identifier,side_or_section,status,standard_price_cents,currency) values
 ('62000000-0000-0000-0000-000000000006','22000000-0000-0000-0000-000000000001','52000000-0000-0000-0000-000000000001','Slot 5','Insert','reserved',10000,'USD'),
 ('62000000-0000-0000-0000-000000000007','22000000-0000-0000-0000-000000000001','52000000-0000-0000-0000-000000000001','Slot 6','Insert','reserved',10000,'USD'),
 ('62000000-0000-0000-0000-000000000008','22000000-0000-0000-0000-000000000001','52000000-0000-0000-0000-000000000001','Slot 7','Insert','reserved',10000,'USD');
insert into public.placements(organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency,category)
values('22000000-0000-0000-0000-000000000001','52000000-0000-0000-0000-000000000001','62000000-0000-0000-0000-000000000006','42000000-0000-0000-0000-000000000001','72000000-0000-0000-0000-000000000001','32000000-0000-0000-0000-000000000003','reserved',10000,'USD','Dental');
insert into public.placements(id,organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency,category,artwork_status) values
 ('82000000-0000-0000-0000-000000000006','22000000-0000-0000-0000-000000000001','52000000-0000-0000-0000-000000000001','62000000-0000-0000-0000-000000000007','42000000-0000-0000-0000-000000000001','72000000-0000-0000-0000-000000000001','32000000-0000-0000-0000-000000000003','reserved',10000,'USD','Dental','received'),
 ('82000000-0000-0000-0000-000000000007','22000000-0000-0000-0000-000000000001','52000000-0000-0000-0000-000000000001','62000000-0000-0000-0000-000000000008','42000000-0000-0000-0000-000000000001','72000000-0000-0000-0000-000000000001','32000000-0000-0000-0000-000000000003','reserved',10000,'USD','Dental','received');

create temporary table artwork_transition_cases(
 case_no integer primary key,
 actor_user_id uuid not null,
 start_status public.artwork_status not null,
 new_status public.artwork_status not null,
 should_succeed boolean not null,
 expected_sqlstate text,
 expected_message text,
 label text not null
);

insert into artwork_transition_cases(case_no,actor_user_id,start_status,new_status,should_succeed,expected_sqlstate,expected_message,label) values
 (1,'12000000-0000-0000-0000-000000000001','not_requested','requested',false,'55000','ARTWORK_REQUEST_REQUIRED','owner must use request RPC for artwork request'),
 (2,'12000000-0000-0000-0000-000000000001','requested','received',false,'55000','ARTWORK_VERSION_REQUIRED','owner must record a version to receive artwork'),
 (3,'12000000-0000-0000-0000-000000000001','received','revision_required',false,'55000','ARTWORK_REVIEW_REQUIRED','owner must use review RPC to require artwork revision'),
 (4,'12000000-0000-0000-0000-000000000001','received','approved',false,'55000','ARTWORK_REVIEW_REQUIRED','owner must use review RPC to approve artwork'),
 (5,'12000000-0000-0000-0000-000000000001','revision_required','received',false,'55000','ARTWORK_VERSION_REQUIRED','owner must record a version to receive revised artwork'),
 (6,'12000000-0000-0000-0000-000000000001','approved','print_ready',false,'55000','ARTWORK_PRINT_READY_RELEASE_REQUIRED','owner must use release RPC to mark artwork print ready'),
 (7,'12000000-0000-0000-0000-000000000008','not_requested','requested',false,'55000','ARTWORK_REQUEST_REQUIRED','administrator must use request RPC for artwork request'),
 (8,'12000000-0000-0000-0000-000000000008','requested','received',false,'55000','ARTWORK_VERSION_REQUIRED','administrator must record a version to receive artwork'),
 (9,'12000000-0000-0000-0000-000000000008','received','revision_required',false,'55000','ARTWORK_REVIEW_REQUIRED','administrator must use review RPC to require artwork revision'),
 (10,'12000000-0000-0000-0000-000000000008','received','approved',false,'55000','ARTWORK_REVIEW_REQUIRED','administrator must use review RPC to approve artwork'),
 (11,'12000000-0000-0000-0000-000000000008','revision_required','received',false,'55000','ARTWORK_VERSION_REQUIRED','administrator must record a version to receive revised artwork'),
 (12,'12000000-0000-0000-0000-000000000008','approved','print_ready',false,'55000','ARTWORK_PRINT_READY_RELEASE_REQUIRED','administrator must use release RPC to mark artwork print ready'),
 (13,'12000000-0000-0000-0000-000000000009','not_requested','requested',false,'55000','ARTWORK_REQUEST_REQUIRED','sales manager must use request RPC for artwork request'),
 (14,'12000000-0000-0000-0000-000000000009','requested','received',false,'55000','ARTWORK_VERSION_REQUIRED','sales manager must record a version to receive artwork'),
 (15,'12000000-0000-0000-0000-000000000009','received','revision_required',false,'55000','ARTWORK_REVIEW_REQUIRED','sales manager must use review RPC to require artwork revision'),
 (16,'12000000-0000-0000-0000-000000000009','revision_required','received',false,'55000','ARTWORK_VERSION_REQUIRED','sales manager must record a version to receive revised artwork'),
 (17,'12000000-0000-0000-0000-000000000002','not_requested','requested',false,'55000','ARTWORK_REQUEST_REQUIRED','designer must use request RPC for artwork request'),
 (18,'12000000-0000-0000-0000-000000000002','requested','received',false,'55000','ARTWORK_VERSION_REQUIRED','designer must record a version to receive artwork'),
 (19,'12000000-0000-0000-0000-000000000002','received','revision_required',false,'55000','ARTWORK_REVIEW_REQUIRED','designer must use review RPC to require artwork revision'),
 (20,'12000000-0000-0000-0000-000000000002','revision_required','received',false,'55000','ARTWORK_VERSION_REQUIRED','designer must record a version to receive revised artwork'),
 (21,'12000000-0000-0000-0000-000000000002','approved','print_ready',false,'55000','ARTWORK_PRINT_READY_RELEASE_REQUIRED','designer must use release RPC to mark artwork print ready'),
 (22,'12000000-0000-0000-0000-000000000003','not_requested','requested',false,'55000','ARTWORK_REQUEST_REQUIRED','assigned salesperson must use request RPC for artwork request'),
 (23,'12000000-0000-0000-0000-000000000003','requested','received',false,'55000','ARTWORK_VERSION_REQUIRED','assigned salesperson must record a version to receive artwork'),
 (24,'12000000-0000-0000-0000-000000000003','received','revision_required',false,'55000','ARTWORK_REVIEW_REQUIRED','assigned salesperson must use review RPC to require artwork revision'),
 (25,'12000000-0000-0000-0000-000000000003','revision_required','received',false,'55000','ARTWORK_VERSION_REQUIRED','assigned salesperson must record a version to receive revised artwork'),
 (26,'12000000-0000-0000-0000-000000000009','received','approved',false,'42501','ARTWORK_TRANSITION_NOT_AUTHORIZED','sales manager may not approve artwork'),
 (27,'12000000-0000-0000-0000-000000000009','approved','print_ready',false,'42501','ARTWORK_TRANSITION_NOT_AUTHORIZED','sales manager may not mark artwork print ready'),
 (28,'12000000-0000-0000-0000-000000000002','received','approved',false,'42501','ARTWORK_TRANSITION_NOT_AUTHORIZED','designer may not approve artwork'),
 (29,'12000000-0000-0000-0000-000000000003','received','approved',false,'42501','ARTWORK_TRANSITION_NOT_AUTHORIZED','assigned salesperson may not approve artwork'),
 (30,'12000000-0000-0000-0000-000000000003','approved','print_ready',false,'42501','ARTWORK_TRANSITION_NOT_AUTHORIZED','assigned salesperson may not mark artwork print ready');

grant select on artwork_transition_cases to authenticated;

insert into public.campaign_slots(id,organization_id,campaign_id,identifier,side_or_section,status,standard_price_cents,currency)
select ('63000000-0000-0000-0000-'||lpad(case_no::text,12,'0'))::uuid,'22000000-0000-0000-0000-000000000001','52000000-0000-0000-0000-000000000001','Matrix '||case_no,'Matrix','reserved',10000,'USD'
from artwork_transition_cases;
insert into public.placements(id,organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency,category,artwork_status)
select ('83000000-0000-0000-0000-'||lpad(case_no::text,12,'0'))::uuid,'22000000-0000-0000-0000-000000000001','52000000-0000-0000-0000-000000000001',('63000000-0000-0000-0000-'||lpad(case_no::text,12,'0'))::uuid,'42000000-0000-0000-0000-000000000001','72000000-0000-0000-0000-000000000001','32000000-0000-0000-0000-000000000003','reserved',10000,'USD','Dental',start_status
from artwork_transition_cases;

-- True multi-session lock behavior is deferred to a separate concurrency test harness.

select results_eq($$select artwork_status from public.placements where campaign_slot_id='62000000-0000-0000-0000-000000000006'$$,array['not_requested'::public.artwork_status],'new placements default to not requested artwork');

select throws_ok($$select public.transition_artwork_status('22000000-0000-0000-0000-000000000001','82000000-0000-0000-0000-000000000001','received')$$,'28000','AUTH_REQUIRED','artwork transition requires authentication');

grant select on public.placements,public.opportunities to authenticated;
create policy test_legacy_placements_read on public.placements for select to authenticated using(public.is_internal_org_member(organization_id));
create policy test_legacy_opportunities_read on public.opportunities for select to authenticated using(public.is_internal_org_member(organization_id));
set local role authenticated;
set local "request.jwt.claim.sub"='12000000-0000-0000-0000-000000000001';
select throws_ok($$select public.transition_artwork_status('22000000-0000-0000-0000-000000000001','82000000-0000-0000-0000-000000000001','received')$$,'55000','ARTWORK_VERSION_REQUIRED','generic transition cannot receive artwork without recording a version');
select results_eq($$select artwork_status from public.placements where id='82000000-0000-0000-0000-000000000001'$$,array['requested'::public.artwork_status],'denied generic receipt leaves artwork status requested');
select throws_ok($$select public.transition_artwork_status('22000000-0000-0000-0000-000000000001','82000000-0000-0000-0000-000000000002','approved')$$,'55000','INVALID_ARTWORK_TRANSITION','invalid skipped artwork transition rejected');
select throws_ok($$select public.transition_artwork_status('22000000-0000-0000-0000-000000000001','82000000-0000-0000-0000-000000000005','received')$$,'22023','INVALID_PLACEMENT','cross-organization artwork transition denied');
select throws_ok($$select public.transition_artwork_status('22000000-0000-0000-0000-000000000001','82000000-0000-0000-0000-000000000003','received')$$,'55000','PLACEMENT_ALREADY_CANCELED','canceled placement cannot change artwork status');
select results_eq($$select count(*) from public.audit_events where event_type='placement.artwork_status_changed' and entity_id='82000000-0000-0000-0000-000000000001'$$,array[0::bigint],'denied generic receipt writes no placement status audit');
select results_eq($$select count(*) from public.audit_events where entity_id='82000000-0000-0000-0000-000000000001'$$,array[0::bigint],'denied generic receipt writes no audit of any type');
select throws_ok($$update public.placements set artwork_status='approved' where id='82000000-0000-0000-0000-000000000004'$$,'42501',null,'direct client placement artwork update remains denied');

set local "request.jwt.claim.sub"='12000000-0000-0000-0000-000000000004';
select throws_ok($$select public.transition_artwork_status('22000000-0000-0000-0000-000000000001','82000000-0000-0000-0000-000000000004','revision_required')$$,'42501','ARTWORK_TRANSITION_NOT_AUTHORIZED','unauthorized role denied');

set local "request.jwt.claim.sub"='12000000-0000-0000-0000-000000000003';
select throws_ok($$select public.transition_artwork_status('22000000-0000-0000-0000-000000000001','82000000-0000-0000-0000-000000000002','requested')$$,'55000','ARTWORK_REQUEST_REQUIRED','assigned salesperson must use request RPC for artwork request');

set local "request.jwt.claim.sub"='12000000-0000-0000-0000-000000000010';
select throws_ok($$select public.transition_artwork_status('22000000-0000-0000-0000-000000000001','82000000-0000-0000-0000-000000000006','revision_required')$$,'55000','ARTWORK_REVIEW_REQUIRED','opportunity-assigned salesperson must use review RPC to require a revision');
select results_eq($$select artwork_status from public.placements where id='82000000-0000-0000-0000-000000000006'$$,array['received'::public.artwork_status],'denied generic review edge leaves artwork status unchanged');
select throws_ok($$select public.transition_artwork_status('22000000-0000-0000-0000-000000000001','82000000-0000-0000-0000-000000000007','approved')$$,'42501','ARTWORK_TRANSITION_NOT_AUTHORIZED','opportunity-assigned salesperson remains limited to the salesperson artwork matrix');
select results_eq($$select artwork_status from public.placements where id='82000000-0000-0000-0000-000000000007'$$,array['received'::public.artwork_status],'denied opportunity-assigned salesperson transition leaves artwork status unchanged');
select results_eq($$select count(*) from public.audit_events where event_type='placement.artwork_status_changed' and entity_id='82000000-0000-0000-0000-000000000007'$$,array[0::bigint],'denied opportunity-assigned salesperson transition writes no artwork audit event');

set local "request.jwt.claim.sub"='12000000-0000-0000-0000-000000000006';
select throws_ok($$select public.transition_artwork_status('22000000-0000-0000-0000-000000000001','82000000-0000-0000-0000-000000000004','revision_required')$$,'42501','ARTWORK_TRANSITION_NOT_AUTHORIZED','unassigned salesperson in the same organization is denied');

set local "request.jwt.claim.sub"='12000000-0000-0000-0000-000000000007';
select throws_ok($$select public.transition_artwork_status('22000000-0000-0000-0000-000000000001','82000000-0000-0000-0000-000000000004','revision_required')$$,'42501','NOT_AUTHORIZED','salesperson belonging to another organization is denied');

select lives_ok(format($$with auth_context as (select set_config('request.jwt.claim.sub',%L,true)) select * from public.transition_artwork_status((select '22000000-0000-0000-0000-000000000001'::uuid from auth_context),%L,%L::public.artwork_status)$$,actor_user_id::text,('83000000-0000-0000-0000-'||lpad(case_no::text,12,'0'))::uuid,new_status),label)
from artwork_transition_cases c
where should_succeed
order by case_no;

select throws_ok(format($$with auth_context as (select set_config('request.jwt.claim.sub',%L,true)) select public.transition_artwork_status((select '22000000-0000-0000-0000-000000000001'::uuid from auth_context),%L,%L::public.artwork_status)$$,actor_user_id::text,('83000000-0000-0000-0000-'||lpad(case_no::text,12,'0'))::uuid,new_status),expected_sqlstate,expected_message,label)
from artwork_transition_cases c
where not should_succeed
order by case_no;

select * from finish();
rollback;

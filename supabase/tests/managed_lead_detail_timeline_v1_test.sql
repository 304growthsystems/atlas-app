begin;
create extension if not exists pgtap;
select no_plan();

select function_privs_are('public', 'get_managed_lead_detail',
  array['uuid','text','integer']::text[], 'authenticated', array['EXECUTE'],
  'authenticated owns the only public detail RPC privilege');
select ok(not pg_catalog.has_function_privilege('authenticated',
  'public.resolve_managed_lead_detail_actor(uuid)', 'EXECUTE'),
  'detail actor resolver remains private');
select ok(not pg_catalog.has_function_privilege('authenticated',
  'public.managed_lead_attempt_key(uuid,uuid,uuid)', 'EXECUTE'),
  'attempt key helper remains private');
select table_privs_are('public', private_table, application_role, array[]::text[],
  application_role || ' has no direct ' || private_table || ' privileges')
from (values ('managed_leads'), ('managed_lead_contact_attempts')) as tables(private_table)
cross join (values ('anon'), ('authenticated'), ('service_role')) as roles(application_role);

insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at) values
  ('e1100000-0000-4000-8000-000000000001','detail-admin@example.com','x','{}',now(),now()),
  ('e1100000-0000-4000-8000-000000000002','detail-sales@example.com','x','{}',now(),now()),
  ('e1100000-0000-4000-8000-000000000003','detail-other@example.com','x','{}',now(),now()),
  ('e1100000-0000-4000-8000-000000000004','detail-owner@example.com','x','{}',now(),now()),
  ('e1100000-0000-4000-8000-000000000005','detail-client-admin@example.com','x','{}',now(),now()),
  ('e1100000-0000-4000-8000-000000000006','detail-client-sales@example.com','x','{}',now(),now());

insert into public.organizations(id,name,timezone,timezone_confirmed,status) values
  ('e1200000-0000-4000-8000-000000000001','304 Detail Provider','America/New_York',true,'active'),
  ('e1200000-0000-4000-8000-000000000002','Detail Client','America/Chicago',true,'active');

insert into public.organization_memberships(id,organization_id,user_id,role,status) values
  ('e1300000-0000-4000-8000-000000000001','e1200000-0000-4000-8000-000000000001','e1100000-0000-4000-8000-000000000001','owner','active'),
  ('e1300000-0000-4000-8000-000000000002','e1200000-0000-4000-8000-000000000001','e1100000-0000-4000-8000-000000000002','salesperson','active'),
  ('e1300000-0000-4000-8000-000000000003','e1200000-0000-4000-8000-000000000001','e1100000-0000-4000-8000-000000000003','salesperson','active'),
  ('e1310000-0000-4000-8000-000000000001','e1200000-0000-4000-8000-000000000002','e1100000-0000-4000-8000-000000000001','administrator','archived'),
  ('e1310000-0000-4000-8000-000000000002','e1200000-0000-4000-8000-000000000002','e1100000-0000-4000-8000-000000000002','salesperson','archived'),
  ('e1310000-0000-4000-8000-000000000003','e1200000-0000-4000-8000-000000000002','e1100000-0000-4000-8000-000000000003','salesperson','archived'),
  ('e1300000-0000-4000-8000-000000000004','e1200000-0000-4000-8000-000000000002','e1100000-0000-4000-8000-000000000004','owner','active'),
  ('e1300000-0000-4000-8000-000000000005','e1200000-0000-4000-8000-000000000002','e1100000-0000-4000-8000-000000000005','administrator','active'),
  ('e1300000-0000-4000-8000-000000000006','e1200000-0000-4000-8000-000000000002','e1100000-0000-4000-8000-000000000006','salesperson','active');

insert into public.profiles(id,display_name,normalized_email,active_organization_id,status) values
  ('e1100000-0000-4000-8000-000000000001','Detail Administrator','detail-admin@example.com','e1200000-0000-4000-8000-000000000002','active'),
  ('e1100000-0000-4000-8000-000000000002','Detail Salesperson','detail-sales@example.com','e1200000-0000-4000-8000-000000000002','active'),
  ('e1100000-0000-4000-8000-000000000003','Other Salesperson','detail-other@example.com','e1200000-0000-4000-8000-000000000002','active'),
  ('e1100000-0000-4000-8000-000000000004','Client Owner','detail-owner@example.com','e1200000-0000-4000-8000-000000000002','active'),
  ('e1100000-0000-4000-8000-000000000005','Client Administrator','detail-client-admin@example.com','e1200000-0000-4000-8000-000000000002','active'),
  ('e1100000-0000-4000-8000-000000000006','Client Salesperson','detail-client-sales@example.com','e1200000-0000-4000-8000-000000000002','active');

insert into public.managed_service_relationships(
  id,provider_organization_id,client_organization_id,scopes,status
) values ('e1400000-0000-4000-8000-000000000001',
  'e1200000-0000-4000-8000-000000000001','e1200000-0000-4000-8000-000000000002',
  array['sales']::public.managed_service_scope[],'active');
insert into public.managed_service_operator_assignments(
  id,relationship_id,provider_organization_id,client_organization_id,
  operator_user_id,provider_membership_id,execution_membership_id,effective_role,scopes,status
) values
  ('e1500000-0000-4000-8000-000000000001','e1400000-0000-4000-8000-000000000001','e1200000-0000-4000-8000-000000000001','e1200000-0000-4000-8000-000000000002','e1100000-0000-4000-8000-000000000001','e1300000-0000-4000-8000-000000000001','e1310000-0000-4000-8000-000000000001','administrator',array['sales']::public.managed_service_scope[],'active'),
  ('e1500000-0000-4000-8000-000000000002','e1400000-0000-4000-8000-000000000001','e1200000-0000-4000-8000-000000000001','e1200000-0000-4000-8000-000000000002','e1100000-0000-4000-8000-000000000002','e1300000-0000-4000-8000-000000000002','e1310000-0000-4000-8000-000000000002','salesperson',array['sales']::public.managed_service_scope[],'active'),
  ('e1500000-0000-4000-8000-000000000003','e1400000-0000-4000-8000-000000000001','e1200000-0000-4000-8000-000000000001','e1200000-0000-4000-8000-000000000002','e1100000-0000-4000-8000-000000000003','e1300000-0000-4000-8000-000000000003','e1310000-0000-4000-8000-000000000003','salesperson',array['sales']::public.managed_service_scope[],'active');

update public.profiles set active_managed_service_assignment_id = case id
  when 'e1100000-0000-4000-8000-000000000001' then 'e1500000-0000-4000-8000-000000000001'::uuid
  when 'e1100000-0000-4000-8000-000000000002' then 'e1500000-0000-4000-8000-000000000002'::uuid
  when 'e1100000-0000-4000-8000-000000000003' then 'e1500000-0000-4000-8000-000000000003'::uuid
end where id in ('e1100000-0000-4000-8000-000000000001','e1100000-0000-4000-8000-000000000002','e1100000-0000-4000-8000-000000000003');

insert into public.managed_leads(
  id,organization_id,provider_organization_id,managed_relationship_id,
  created_by_assignment_id,assigned_assignment_id,business_name,contact_name,
  contact_email,source_label,context_note,stage,next_follow_up_on,version,created_at,updated_at
) values
  ('e1600000-0000-4000-8000-000000000001','e1200000-0000-4000-8000-000000000002','e1200000-0000-4000-8000-000000000001','e1400000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000002','Atlas Dental','Morgan Lee','morgan@example.com','Referral','Provider private context.','qualified','2026-09-01',3,'2026-08-20 14:00+00','2026-08-22 16:00+00'),
  ('e1600000-0000-4000-8000-000000000002','e1200000-0000-4000-8000-000000000002','e1200000-0000-4000-8000-000000000001','e1400000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000001','e1500000-0000-4000-8000-000000000003','Empty History Lead','Taylor Kim','taylor@example.com','Referral',null,'new','2026-09-02',1,'2026-08-20 14:00+00','2026-08-20 14:00+00');
insert into public.managed_lead_contact_attempts(
  id,organization_id,managed_lead_id,actor_membership_id,actor_assignment_id,
  channel,outcome,summary,resulting_stage,next_follow_up_on,lead_version,attempted_at
) values
  ('e1700000-0000-4000-8000-000000000001','e1200000-0000-4000-8000-000000000002','e1600000-0000-4000-8000-000000000001','e1310000-0000-4000-8000-000000000002','e1500000-0000-4000-8000-000000000002','email','email_sent','Sent private outline.','follow_up','2026-08-28',2,'2026-08-21 15:00+00'),
  ('e1700000-0000-4000-8000-000000000002','e1200000-0000-4000-8000-000000000002','e1600000-0000-4000-8000-000000000001','e1310000-0000-4000-8000-000000000002','e1500000-0000-4000-8000-000000000002','phone','connected','Private qualification detail.','qualified','2026-09-01',3,'2026-08-22 16:00+00');

select pg_catalog.set_config('atlas.detail.admin_key', public.managed_lead_key('e1100000-0000-4000-8000-000000000001','e1600000-0000-4000-8000-000000000001','e1200000-0000-4000-8000-000000000002'), true);
select pg_catalog.set_config('atlas.detail.sales_key', public.managed_lead_key('e1100000-0000-4000-8000-000000000002','e1600000-0000-4000-8000-000000000001','e1200000-0000-4000-8000-000000000002'), true);
select pg_catalog.set_config('atlas.detail.other_key', public.managed_lead_key('e1100000-0000-4000-8000-000000000003','e1600000-0000-4000-8000-000000000001','e1200000-0000-4000-8000-000000000002'), true);
select pg_catalog.set_config('atlas.detail.empty_key', public.managed_lead_key('e1100000-0000-4000-8000-000000000001','e1600000-0000-4000-8000-000000000002','e1200000-0000-4000-8000-000000000002'), true);
select pg_catalog.set_config('atlas.detail.owner_key', public.managed_lead_key('e1100000-0000-4000-8000-000000000004','e1600000-0000-4000-8000-000000000001','e1200000-0000-4000-8000-000000000002'), true);

set local request.jwt.claim.sub = 'e1100000-0000-4000-8000-000000000001';
set local request.jwt.claim.role = 'authenticated';
set local role authenticated;
select is((select pg_catalog.count(*) from public.get_managed_lead_detail('e1200000-0000-4000-8000-000000000002',pg_catalog.current_setting('atlas.detail.admin_key'),50)),2::bigint,'provider administrator receives bounded history');
select is((select viewer_kind from public.get_managed_lead_detail('e1200000-0000-4000-8000-000000000002',pg_catalog.current_setting('atlas.detail.admin_key'),50) limit 1),'provider','provider projection is explicit');
select is((select context_note from public.get_managed_lead_detail('e1200000-0000-4000-8000-000000000002',pg_catalog.current_setting('atlas.detail.admin_key'),50) limit 1),'Provider private context.','provider context is projected');
select is((select attempt_summary from public.get_managed_lead_detail('e1200000-0000-4000-8000-000000000002',pg_catalog.current_setting('atlas.detail.admin_key'),50) limit 1),'Private qualification detail.','attempts are newest first');
select is((select is_truncated from public.get_managed_lead_detail('e1200000-0000-4000-8000-000000000002',pg_catalog.current_setting('atlas.detail.admin_key'),1)),true,'bounded history declares truncation');
select is((select evaluation_complete from public.get_managed_lead_detail('e1200000-0000-4000-8000-000000000002',pg_catalog.current_setting('atlas.detail.admin_key'),1)),false,'truncated history is incomplete');
select is((select attempt_key is null from public.get_managed_lead_detail('e1200000-0000-4000-8000-000000000002',pg_catalog.current_setting('atlas.detail.empty_key'),50)),true,'zero history uses explicit sentinel');
select throws_ok($$select * from public.get_managed_lead_detail('e1200000-0000-4000-8000-000000000002','msp1_bad',50)$$,'22023','MANAGED_LEAD_INVALID_INPUT','malformed key is rejected');
select throws_ok(pg_catalog.format($sql$select * from public.get_managed_lead_detail('e1200000-0000-4000-8000-000000000002',%L,101)$sql$,pg_catalog.current_setting('atlas.detail.admin_key')),'22023','MANAGED_LEAD_INVALID_INPUT','unbounded limit is rejected');
reset role;

set local request.jwt.claim.sub = 'e1100000-0000-4000-8000-000000000002';
set local role authenticated;
select is((select pg_catalog.count(*) from public.get_managed_lead_detail('e1200000-0000-4000-8000-000000000002',pg_catalog.current_setting('atlas.detail.sales_key'),50)),2::bigint,'assigned salesperson receives its lead');
select is((select pg_catalog.count(*) from public.get_managed_lead_detail('e1200000-0000-4000-8000-000000000002',pg_catalog.current_setting('atlas.detail.admin_key'),50)),0::bigint,'another actor opaque key cannot be replayed');
reset role;

set local request.jwt.claim.sub = 'e1100000-0000-4000-8000-000000000003';
set local role authenticated;
select is((select pg_catalog.count(*) from public.get_managed_lead_detail('e1200000-0000-4000-8000-000000000002',pg_catalog.current_setting('atlas.detail.other_key'),50)),0::bigint,'unassigned salesperson cannot read exact lead');
reset role;

set local request.jwt.claim.sub = 'e1100000-0000-4000-8000-000000000004';
set local role authenticated;
select is((select viewer_kind from public.get_managed_lead_detail('e1200000-0000-4000-8000-000000000002',pg_catalog.current_setting('atlas.detail.owner_key'),50) limit 1),'client','Client Owner has a direct safe projection');
select is((select pg_catalog.bool_and(context_note is null and attempt_summary is null and assigned_operator_name = '304 team' and recorded_by_name = '304 team') from public.get_managed_lead_detail('e1200000-0000-4000-8000-000000000002',pg_catalog.current_setting('atlas.detail.owner_key'),50)),true,'direct projection excludes provider notes and individual attribution');
reset role;

set local request.jwt.claim.sub = 'e1100000-0000-4000-8000-000000000006';
set local role authenticated;
select throws_ok(pg_catalog.format($sql$select * from public.get_managed_lead_detail('e1200000-0000-4000-8000-000000000002',%L,50)$sql$,pg_catalog.current_setting('atlas.detail.owner_key')),'42501','NOT_AUTHORIZED','direct Client Salesperson is not granted detail authority');
reset role;

update public.organizations set timezone_confirmed = false where id = 'e1200000-0000-4000-8000-000000000002';
set local request.jwt.claim.sub = 'e1100000-0000-4000-8000-000000000001';
set local role authenticated;
select is((select evaluation_complete from public.get_managed_lead_detail('e1200000-0000-4000-8000-000000000002',pg_catalog.current_setting('atlas.detail.admin_key'),50) limit 1),false,'unconfirmed Client timezone prevents complete timeline semantics');
reset role;

update public.managed_service_operator_assignments set status = 'revoked', revoked_at = pg_catalog.transaction_timestamp(), version = version + 1 where id = 'e1500000-0000-4000-8000-000000000002';
set local request.jwt.claim.sub = 'e1100000-0000-4000-8000-000000000002';
set local role authenticated;
select throws_ok(pg_catalog.format($sql$select * from public.get_managed_lead_detail('e1200000-0000-4000-8000-000000000002',%L,50)$sql$,pg_catalog.current_setting('atlas.detail.sales_key')),'42501','NOT_AUTHORIZED','assignment revocation immediately removes detail access');
reset role;

select * from finish();
rollback;

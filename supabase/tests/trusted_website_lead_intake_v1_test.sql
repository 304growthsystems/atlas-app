begin;
create extension if not exists pgtap;
select no_plan();

select has_table('public','trusted_website_lead_sources','trusted source registry exists');
select has_table('public','trusted_website_lead_intakes','private intake evidence exists');
select has_table('public','trusted_website_lead_intake_events','immutable intake events exist');
select has_trigger('public','trusted_website_lead_intakes',
  'trusted_website_lead_intakes_reject_mutation','intake evidence rejects mutation');
select has_trigger('public','trusted_website_lead_intake_events',
  'trusted_website_lead_intake_events_reject_mutation','intake events reject mutation');
select table_privs_are('public', private_table, application_role, array[]::text[],
  application_role || ' has no direct ' || private_table || ' privileges')
from (values ('trusted_website_lead_sources'),('trusted_website_lead_intakes'),
  ('trusted_website_lead_intake_events')) private_tables(private_table)
cross join (values ('anon'),('authenticated'),('service_role')) roles(application_role);
select function_privs_are('public','get_trusted_website_lead_source_verification',
  array['text'],'service_role',array['EXECUTE'],'source verification is service-role-only');
select function_privs_are('public','ingest_trusted_website_lead',array[
  'text','text','text','text','timestamp with time zone','text','text','text',
  'text','text','text','text','text','text[]','text','text','jsonb',
  'timestamp with time zone'
], 'service_role',array['EXECUTE'],'intake mutation is service-role-only');
select ok(not pg_catalog.has_function_privilege('anon',
  'public.ingest_trusted_website_lead(text,text,text,text,timestamptz,text,text,text,text,text,text,text,text,text[],text,text,jsonb,timestamptz)',
  'EXECUTE'),'anonymous callers cannot invoke intake mutation');
select ok(not pg_catalog.has_function_privilege('authenticated',
  'public.get_trusted_website_lead_source_verification(text)','EXECUTE'),
  'ordinary application users cannot read verification provisioning');

insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
values ('ee100000-0000-4000-8000-000000000001','trusted-owner@test.invalid','x','{}',now(),now());
insert into public.organizations(id,name,timezone,timezone_confirmed,status) values
  ('ee200000-0000-4000-8000-000000000001','Trusted Intake Provider','America/New_York',true,'active'),
  ('ee200000-0000-4000-8000-000000000002','Trusted Intake Client','America/New_York',true,'active');
insert into public.organization_memberships(id,organization_id,user_id,role,status) values
  ('ee300000-0000-4000-8000-000000000001','ee200000-0000-4000-8000-000000000001','ee100000-0000-4000-8000-000000000001','owner','active'),
  ('ee300000-0000-4000-8000-000000000002','ee200000-0000-4000-8000-000000000002','ee100000-0000-4000-8000-000000000001','administrator','archived');
insert into public.profiles(id,display_name,normalized_email,active_organization_id,status)
values ('ee100000-0000-4000-8000-000000000001','Trusted Intake Owner',
  'trusted-owner@test.invalid','ee200000-0000-4000-8000-000000000002','active');
insert into public.managed_service_relationships(
  id,provider_organization_id,client_organization_id,scopes,status
) values ('ee400000-0000-4000-8000-000000000001',
  'ee200000-0000-4000-8000-000000000001','ee200000-0000-4000-8000-000000000002',
  array['sales']::public.managed_service_scope[],'active');
insert into public.managed_service_operator_assignments(
  id,relationship_id,provider_organization_id,client_organization_id,
  operator_user_id,provider_membership_id,execution_membership_id,
  effective_role,scopes,status
) values ('ee500000-0000-4000-8000-000000000001',
  'ee400000-0000-4000-8000-000000000001','ee200000-0000-4000-8000-000000000001',
  'ee200000-0000-4000-8000-000000000002','ee100000-0000-4000-8000-000000000001',
  'ee300000-0000-4000-8000-000000000001','ee300000-0000-4000-8000-000000000002',
  'administrator',array['sales']::public.managed_service_scope[],'active');
insert into public.clients(id,organization_id,name,normalized_name,status)
values ('ee600000-0000-4000-8000-000000000001','ee200000-0000-4000-8000-000000000002',
  'Trusted Intake Client Record','trusted intake client record','active');
insert into public.service_definitions(id,organization_id,code,name,status)
values ('ee700000-0000-4000-8000-000000000001','ee200000-0000-4000-8000-000000000002',
  'website_care','Website Care','active');

insert into public.trusted_website_lead_sources(
  id,source_key,organization_id,client_id,provider_organization_id,
  managed_relationship_id,routing_assignment_id,external_system_reference,
  external_site_reference,external_form_reference,source_label,
  verification_public_key,status
) values
  ('ee800000-0000-4000-8000-000000000001','wli1_'||repeat('a',64),
    'ee200000-0000-4000-8000-000000000002','ee600000-0000-4000-8000-000000000001',
    'ee200000-0000-4000-8000-000000000001','ee400000-0000-4000-8000-000000000001',
    'ee500000-0000-4000-8000-000000000001','atlas-sites-studio','site-fixture','contact',
    'Website inquiry',decode(repeat('11',32),'hex'),'active'),
  ('ee800000-0000-4000-8000-000000000002','wli1_'||repeat('b',64),
    'ee200000-0000-4000-8000-000000000002',null,
    'ee200000-0000-4000-8000-000000000001','ee400000-0000-4000-8000-000000000001',
    'ee500000-0000-4000-8000-000000000001','atlas-sites-studio','other-site',null,
    'Website inquiry',decode(repeat('22',32),'hex'),'active'),
  ('ee800000-0000-4000-8000-000000000003','wli1_'||repeat('c',64),
    'ee200000-0000-4000-8000-000000000002',null,
    'ee200000-0000-4000-8000-000000000001','ee400000-0000-4000-8000-000000000001',
    'ee500000-0000-4000-8000-000000000001','atlas-sites-studio','inactive-site',null,
    'Website inquiry',decode(repeat('33',32),'hex'),'inactive');

set local role service_role;
select is((select accepted_schema_version from public.get_trusted_website_lead_source_verification(
  'wli1_'||repeat('a',64))),'atlas.website-lead.v1','active source exposes bounded verification policy');
select is((select pg_catalog.length(pg_catalog.decode(verification_public_key_base64,'base64'))
  from public.get_trusted_website_lead_source_verification('wli1_'||repeat('a',64))),
  32,'verification returns one raw Ed25519 public key');
select is_empty($$select * from public.get_trusted_website_lead_source_verification(
  'wli1_'||repeat('c',64))$$,'inactive source is indistinguishable from an unknown source');

select pg_catalog.set_config('atlas.intake_a_lead',(select lead_id::text
from public.ingest_trusted_website_lead(
  'wli1_'||repeat('a',64),encode(digest(decode(repeat('11',32),'hex'),'sha256'),'hex'),
  'atlas.website-lead.v1','submission-001',transaction_timestamp(),'site-fixture','contact',
  '  Avery Customer  ','  Example Studio  ','AVERY@EXAMPLE.COM',null,
  'Please tell me about website care.','website_care',array[]::text[],
  'email','consent-001','{"campaign":"fictional"}'::jsonb,transaction_timestamp()
) where not replayed),true);
reset role;
select is((select business_name from public.managed_leads
  where id=current_setting('atlas.intake_a_lead')::uuid),'Example Studio',
  'valid intake creates a normalized Managed Lead');
select is((select contact_email from public.managed_leads
  where id=current_setting('atlas.intake_a_lead')::uuid),'avery@example.com',
  'valid intake normalizes email');
select is((select assigned_assignment_id from public.managed_leads
  where id=current_setting('atlas.intake_a_lead')::uuid),
  'ee500000-0000-4000-8000-000000000001'::uuid,
  'routing owner comes only from source provisioning');
select is((select organization_id from public.managed_leads
  where id=current_setting('atlas.intake_a_lead')::uuid),
  'ee200000-0000-4000-8000-000000000002'::uuid,
  'target Organization comes only from source provisioning');
select is((select normalized_payload->>'primary_service_code'
  from public.trusted_website_lead_intakes),'website_care',
  'Service interest lineage is preserved privately');
select is((select client_id from public.trusted_website_lead_intakes),
  'ee600000-0000-4000-8000-000000000001'::uuid,
  'optional Client mapping is snapshotted in immutable intake lineage');
select is((select source_key_snapshot from public.trusted_website_lead_intakes),
  'wli1_'||repeat('a',64),'source identity is snapshotted in immutable intake lineage');
select is((select pg_catalog.count(*) from public.trusted_website_lead_intake_events),
  1::bigint,'one immutable accepted event exists');

set local role service_role;
select is((select lead_id from public.ingest_trusted_website_lead(
  'wli1_'||repeat('a',64),encode(digest(decode(repeat('11',32),'hex'),'sha256'),'hex'),
  'atlas.website-lead.v1','submission-001',transaction_timestamp(),'site-fixture','contact',
  'Avery Customer','Example Studio','avery@example.com',null,
  'Please tell me about website care.','website_care',array[]::text[],
  'email','consent-001','{"campaign":"fictional"}'::jsonb,transaction_timestamp()
) where replayed),current_setting('atlas.intake_a_lead')::uuid,
  'exact normalized replay returns the established Lead');
select throws_ok($$select * from public.ingest_trusted_website_lead(
  'wli1_'||repeat('a',64),encode(digest(decode(repeat('11',32),'hex'),'sha256'),'hex'),
  'atlas.website-lead.v1','submission-001',statement_timestamp(),'site-fixture','contact',
  'Avery Customer','Example Studio','avery@example.com',null,
  'Changed message','website_care',array[]::text[],'email','consent-001',
  '{"campaign":"fictional"}'::jsonb,statement_timestamp())$$,
  '23505','TRUSTED_INTAKE_OPERATION_CONFLICT','changed replay conflicts');
select throws_ok($$select * from public.ingest_trusted_website_lead(
  'wli1_'||repeat('a',64),encode(digest(decode(repeat('11',32),'hex'),'sha256'),'hex'),
  'atlas.website-lead.v1','submission-unsupported',statement_timestamp(),'site-fixture','contact',
  'Avery Customer',null,'avery@example.com',null,null,'missing_service',array[]::text[],
  'email',null,'{}'::jsonb,statement_timestamp())$$,
  '22023','TRUSTED_INTAKE_INVALID_INPUT','unsupported Service interest creates no Lead');
select throws_ok($$select * from public.ingest_trusted_website_lead(
  'wli1_'||repeat('a',64),encode(digest(decode(repeat('11',32),'hex'),'sha256'),'hex'),
  'atlas.website-lead.v1','submission-site',statement_timestamp(),'wrong-site','contact',
  'Avery Customer',null,'avery@example.com',null,null,null,array[]::text[],
  'email',null,'{}'::jsonb,statement_timestamp())$$,
  '22023','TRUSTED_INTAKE_INVALID_INPUT','body site identity cannot redirect source authority');

select isnt((select lead_id from public.ingest_trusted_website_lead(
  'wli1_'||repeat('b',64),encode(digest(decode(repeat('22',32),'hex'),'sha256'),'hex'),
  'atlas.website-lead.v1','submission-001',statement_timestamp(),'other-site',null,
  'Avery Customer',null,null,'(555) 010-2200',null,null,array[]::text[],
  'phone',null,'{}'::jsonb,statement_timestamp()
) where not replayed),current_setting('atlas.intake_a_lead')::uuid,
  'submission identity is source-scoped and never replays another source Lead');
reset role;

select is((select pg_catalog.count(*) from public.managed_leads
  where organization_id='ee200000-0000-4000-8000-000000000002'),2::bigint,
  'replays and rejected payloads leave exactly two source-scoped Leads');
select is((select pg_catalog.count(*) from public.general_sales_opportunities
  where organization_id='ee200000-0000-4000-8000-000000000002'),0::bigint,
  'trusted intake creates no Opportunity');
select is((select pg_catalog.count(*) from public.client_services
  where organization_id='ee200000-0000-4000-8000-000000000002'),0::bigint,
  'trusted intake creates no Client Service');
select is((select pg_catalog.count(*) from public.client_requests
  where organization_id='ee200000-0000-4000-8000-000000000002'),0::bigint,
  'trusted intake creates no Client Request');
select is((select pg_catalog.count(*) from public.opportunities
  where organization_id='ee200000-0000-4000-8000-000000000002'),0::bigint,
  'trusted intake creates no Direct Mail state');
select throws_ok($$delete from public.trusted_website_lead_intakes$$,
  '55000','TRUSTED_INTAKE_INVARIANT_FAILURE','intake evidence is immutable');
select throws_ok($$update public.trusted_website_lead_intake_events
  set event_type='lead_created'$$,'55000','TRUSTED_INTAKE_INVARIANT_FAILURE',
  'intake event evidence is immutable');

update public.trusted_website_lead_sources set status='inactive',updated_at=statement_timestamp()
where id='ee800000-0000-4000-8000-000000000002';
set local role service_role;
select throws_ok($$select * from public.ingest_trusted_website_lead(
  'wli1_'||repeat('b',64),encode(digest(decode(repeat('22',32),'hex'),'sha256'),'hex'),
  'atlas.website-lead.v1','submission-disabled',statement_timestamp(),'other-site',null,
  'Blocked',null,'blocked@example.com',null,null,null,array[]::text[],
  'email',null,'{}'::jsonb,statement_timestamp())$$,
  '42501','TRUSTED_INTAKE_NOT_AUTHORIZED','source deactivation is immediate');
reset role;

set local session_replication_role=replica;
update public.managed_service_operator_assignments set status='revoked',
  revoked_at=statement_timestamp()
where id='ee500000-0000-4000-8000-000000000001';
set local session_replication_role=origin;
set local role service_role;
select throws_ok($$select * from public.ingest_trusted_website_lead(
  'wli1_'||repeat('a',64),encode(digest(decode(repeat('11',32),'hex'),'sha256'),'hex'),
  'atlas.website-lead.v1','submission-stale-owner',statement_timestamp(),'site-fixture','contact',
  'Blocked',null,'blocked@example.com',null,null,null,array[]::text[],
  'email',null,'{}'::jsonb,statement_timestamp())$$,
  '55000','TRUSTED_INTAKE_CONFIGURATION_UNAVAILABLE',
  'stale routing owner creates no partial Lead or evidence');
reset role;
select is((select pg_catalog.count(*) from public.managed_leads
  where organization_id='ee200000-0000-4000-8000-000000000002'),2::bigint,
  'source and routing revocation failures leave no partial Lead');
select is((select pg_catalog.count(*) from public.trusted_website_lead_intakes),
  2::bigint,'only accepted source-scoped operations persist');

select * from finish();
rollback;

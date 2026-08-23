begin;
select no_plan();

select has_table('public','service_delivery_playbooks','private Playbook identity exists');
select has_table('public','service_delivery_playbook_versions','version aggregate exists');
select has_table('public','service_delivery_playbook_obligation_templates','obligation templates are normalized');
select has_table('public','service_delivery_playbook_request_templates','Request templates are normalized');
select has_table('public','service_delivery_playbook_applications','application evidence exists');
select has_table('public','service_delivery_playbook_application_obligations','obligation lineage exists');
select has_table('public','service_delivery_playbook_application_requests','Request lineage exists');
select has_table('public','service_delivery_playbook_events','immutable lifecycle evidence exists');
select has_table('public','service_delivery_playbook_operations','immutable replay evidence exists');

select ok((select bool_and(class.relrowsecurity)
  from pg_catalog.pg_class as class
  where class.oid in (
    'public.service_delivery_playbooks'::regclass,
    'public.service_delivery_playbook_versions'::regclass,
    'public.service_delivery_playbook_obligation_templates'::regclass,
    'public.service_delivery_playbook_request_templates'::regclass,
    'public.service_delivery_playbook_applications'::regclass,
    'public.service_delivery_playbook_application_obligations'::regclass,
    'public.service_delivery_playbook_application_requests'::regclass,
    'public.service_delivery_playbook_events'::regclass,
    'public.service_delivery_playbook_operations'::regclass
  )), 'every Playbook table has RLS enabled');
select ok(not exists (select 1 from pg_catalog.pg_policies
  where schemaname='public' and tablename like 'service_delivery_playbook%'),
  'private Playbook tables have zero RLS policies');
select ok((select bool_and(
    not pg_catalog.has_table_privilege('authenticated',table_name,'select')
    and not pg_catalog.has_table_privilege('authenticated',table_name,'insert')
    and not pg_catalog.has_table_privilege('service_role',table_name,'select')
  ) from (values
    ('public.service_delivery_playbooks'),
    ('public.service_delivery_playbook_versions'),
    ('public.service_delivery_playbook_obligation_templates'),
    ('public.service_delivery_playbook_request_templates'),
    ('public.service_delivery_playbook_applications'),
    ('public.service_delivery_playbook_application_obligations'),
    ('public.service_delivery_playbook_application_requests'),
    ('public.service_delivery_playbook_events'),
    ('public.service_delivery_playbook_operations')
  ) as private_table(table_name)), 'application and service roles have no direct table privileges');

select has_trigger('public','service_delivery_playbook_versions',
  'service_delivery_playbook_versions_guard_mutation','version mutation is guarded');
select has_trigger('public','service_delivery_playbook_obligation_templates',
  'service_delivery_playbook_obligation_templates_guard_mutation','obligation templates are guarded');
select has_trigger('public','service_delivery_playbook_request_templates',
  'service_delivery_playbook_request_templates_guard_mutation','Request templates are guarded');
select has_trigger('public','service_delivery_playbook_applications',
  'service_delivery_playbook_applications_reject_mutation','applications are immutable');
select has_trigger('public','service_delivery_playbook_events',
  'service_delivery_playbook_events_reject_mutation','events are immutable');
select has_trigger('public','service_delivery_playbook_operations',
  'service_delivery_playbook_operations_reject_mutation','operations are immutable');

select has_function('public','create_service_delivery_playbook_draft',
  array['uuid','text','uuid','text','text'],'browser-safe draft command exists');
select has_function('public','replace_service_delivery_playbook_draft',
  array['uuid','text','text','bigint','uuid','text','text','jsonb','jsonb'],
  'stale-safe full draft replacement exists');
select has_function('public','activate_service_delivery_playbook_version',
  array['uuid','text','text','bigint','uuid'],'immutable activation command exists');
select has_function('public','get_service_delivery_playbooks',array['uuid','text'],
  'browser-safe Playbook projection exists');
select has_function('public','get_service_delivery_playbook_application_options',
  array['uuid','text','text','integer'],'opaque application options exist');
select has_function('public','apply_service_delivery_playbook',
  array['uuid','text','text','bigint','text','text','date','uuid'],
  'atomic opaque application command exists');
select hasnt_function('public','adopt_service_delivery_playbook_version',
  'adoption is deliberately absent from V1');
select hasnt_table('public','service_delivery_playbook_task_templates',
  'Task templates are deliberately absent from V1');

insert into auth.users(
  id,instance_id,aud,role,email,encrypted_password,
  raw_app_meta_data,raw_user_meta_data,created_at,updated_at
) values
  ('ab280000-0000-4000-8000-000000000001','00000000-0000-0000-0000-000000000000',
    'authenticated','authenticated','playbook-client-owner@local.test','x','{}','{}',now(),now()),
  ('ab280000-0000-4000-8000-000000000002','00000000-0000-0000-0000-000000000000',
    'authenticated','authenticated','playbook-provider@local.test','x','{}','{}',now(),now()),
  ('ab280000-0000-4000-8000-000000000003','00000000-0000-0000-0000-000000000000',
    'authenticated','authenticated','playbook-scope-provider@local.test','x','{}','{}',now(),now());

insert into public.organizations(id,name,timezone,status,timezone_confirmed) values
  ('aa280000-0000-4000-8000-000000000001','Playbook Client','America/New_York','active',true),
  ('aa280000-0000-4000-8000-000000000002','Playbook Provider','America/New_York','active',true),
  ('aa280000-0000-4000-8000-000000000003','Foreign Organization','America/Chicago','active',true);

insert into public.profiles(id,display_name,normalized_email,active_organization_id,status) values
  ('ab280000-0000-4000-8000-000000000001','Client Owner',
    'playbook-client-owner@local.test','aa280000-0000-4000-8000-000000000001','active'),
  ('ab280000-0000-4000-8000-000000000002','Provider Operator',
    'playbook-provider@local.test','aa280000-0000-4000-8000-000000000001','active'),
  ('ab280000-0000-4000-8000-000000000003','Scope Operator',
    'playbook-scope-provider@local.test','aa280000-0000-4000-8000-000000000001','active');

insert into public.organization_memberships(id,organization_id,user_id,role,status) values
  ('ac280000-0000-4000-8000-000000000001','aa280000-0000-4000-8000-000000000001',
    'ab280000-0000-4000-8000-000000000001','owner','active'),
  ('ac280000-0000-4000-8000-000000000002','aa280000-0000-4000-8000-000000000002',
    'ab280000-0000-4000-8000-000000000002','owner','active'),
  ('ac280000-0000-4000-8000-000000000003','aa280000-0000-4000-8000-000000000001',
    'ab280000-0000-4000-8000-000000000002','administrator','archived'),
  ('ac280000-0000-4000-8000-000000000004','aa280000-0000-4000-8000-000000000002',
    'ab280000-0000-4000-8000-000000000003','owner','active'),
  ('ac280000-0000-4000-8000-000000000005','aa280000-0000-4000-8000-000000000001',
    'ab280000-0000-4000-8000-000000000003','administrator','archived');

insert into public.organization_client_operations_entitlements(organization_id,enabled)
values ('aa280000-0000-4000-8000-000000000001',true)
on conflict (organization_id) do update set enabled=excluded.enabled;

insert into public.service_definitions(id,organization_id,code,name,status)
values ('ad280000-0000-4000-8000-000000000001',
  'aa280000-0000-4000-8000-000000000001','monthly_care','Monthly Care','active');

insert into public.clients(
  id,organization_id,name,normalized_name,status,primary_account_owner_membership_id
) values
  ('ae280000-0000-4000-8000-000000000001','aa280000-0000-4000-8000-000000000001',
    'Atomic Client','atomic client','active','ac280000-0000-4000-8000-000000000001'),
  ('ae280000-0000-4000-8000-000000000002','aa280000-0000-4000-8000-000000000001',
    'Scope Client','scope client','active','ac280000-0000-4000-8000-000000000001'),
  ('ae280000-0000-4000-8000-000000000003','aa280000-0000-4000-8000-000000000001',
    'Revoked Client','revoked client','active','ac280000-0000-4000-8000-000000000001');

insert into public.managed_service_relationships(
  id,provider_organization_id,client_organization_id,scopes,status
) values (
  'af280000-0000-4000-8000-000000000001',
  'aa280000-0000-4000-8000-000000000002','aa280000-0000-4000-8000-000000000001',
  array['client_requests','service_delivery']::public.managed_service_scope[],'active'
);
insert into public.managed_service_operator_assignments(
  id,relationship_id,provider_organization_id,client_organization_id,
  operator_user_id,provider_membership_id,execution_membership_id,
  effective_role,scopes,status
) values (
  'b0280000-0000-4000-8000-000000000001','af280000-0000-4000-8000-000000000001',
  'aa280000-0000-4000-8000-000000000002','aa280000-0000-4000-8000-000000000001',
  'ab280000-0000-4000-8000-000000000002','ac280000-0000-4000-8000-000000000002',
  'ac280000-0000-4000-8000-000000000003','administrator',
  array['client_requests','service_delivery']::public.managed_service_scope[],'active'
),(
  'b0280000-0000-4000-8000-000000000002','af280000-0000-4000-8000-000000000001',
  'aa280000-0000-4000-8000-000000000002','aa280000-0000-4000-8000-000000000001',
  'ab280000-0000-4000-8000-000000000003','ac280000-0000-4000-8000-000000000004',
  'ac280000-0000-4000-8000-000000000005','administrator',
  array['service_delivery']::public.managed_service_scope[],'active'
);
update public.profiles set active_managed_service_assignment_id=
  'b0280000-0000-4000-8000-000000000001'
where id='ab280000-0000-4000-8000-000000000002';
update public.profiles set active_managed_service_assignment_id=
  'b0280000-0000-4000-8000-000000000002'
where id='ab280000-0000-4000-8000-000000000003';

set local request.jwt.claim.sub='ab280000-0000-4000-8000-000000000001';
set local request.jwt.claim.role='authenticated';
set local role authenticated;

create temporary table playbook_created on commit drop as
select * from public.create_service_delivery_playbook_draft(
  'aa280000-0000-4000-8000-000000000001','monthly_care',
  'b1280000-0000-4000-8000-000000000001','Monthly Care Delivery',
  'Repeatable monthly delivery.'
);
select is((select playbook_state from playbook_created),
  'draft'::public.service_delivery_playbook_state,'draft starts in Draft');
select is((select playbook_revision from playbook_created),1::bigint,
  'draft starts at revision one');
select matches((select playbook_key from playbook_created),'^msp1_[0-9a-f]{64}$',
  'draft returns an opaque actor-bound key');
select ok(not (select replayed from playbook_created),'first draft command is not replayed');
select ok((select replayed from public.create_service_delivery_playbook_draft(
  'aa280000-0000-4000-8000-000000000001','monthly_care',
  'b1280000-0000-4000-8000-000000000001','Monthly Care Delivery',
  'Repeatable monthly delivery.')),'exact draft replay is explicit');
select throws_ok($$select * from public.create_service_delivery_playbook_draft(
  'aa280000-0000-4000-8000-000000000001','monthly_care',
  'b1280000-0000-4000-8000-000000000001','Changed Replay',null)$$,
  '55000','SERVICE_PLAYBOOK_OPERATION_CONFLICT','changed draft replay conflicts');

select throws_ok(format($sql$select * from public.replace_service_delivery_playbook_draft(
  'aa280000-0000-4000-8000-000000000001','monthly_care',%L,1,
  'b1280000-0000-4000-8000-000000000002','Monthly Care Delivery',null,
  '[{"family_code":"monthly_review","title":"Monthly Review","instructions":null,
    "schedule_type":"monthly","first_due_offset_days":0,
    "completion_evidence_required":true,"responsible_role":"owner",
    "display_order":1,"unexpected":true}]'::jsonb,'[]'::jsonb)$sql$,
  (select playbook_key from playbook_created)),
  '22023','SERVICE_PLAYBOOK_INVALID_TEMPLATES','unknown template keys fail closed');
reset role;
select is((select count(*) from public.service_delivery_playbook_operations
  where operation_id='b1280000-0000-4000-8000-000000000002'),0::bigint,
  'invalid templates leave no operation residue');
set local role authenticated;

create temporary table playbook_replaced on commit drop as
select * from public.replace_service_delivery_playbook_draft(
  'aa280000-0000-4000-8000-000000000001','monthly_care',
  (select playbook_key from playbook_created),1,
  'b1280000-0000-4000-8000-000000000003','Monthly Care Delivery',
  'Repeatable monthly delivery with one Client approval.',
  '[{"family_code":"monthly_review","title":"Monthly Review",
    "instructions":"Record the completed monthly review.","schedule_type":"monthly",
    "first_due_offset_days":0,"completion_evidence_required":true,
    "responsible_role":"owner","display_order":1}]'::jsonb,
  '[{"family_code":"approve_content","kind":"approval",
    "title":"Approve monthly content","instructions":"Review and approve the monthly content.",
    "channel":"email","sensitivity":"standard","first_due_offset_days":2,
    "responsible_role":"owner","display_order":1}]'::jsonb
);
select is((select playbook_revision from playbook_replaced),2::bigint,
  'full replacement advances the draft revision');
select is((select obligation_template_count from playbook_replaced),1,
  'replacement stores one obligation template');
select is((select request_template_count from playbook_replaced),1,
  'replacement stores one Request template');
select throws_ok(format($sql$select * from public.replace_service_delivery_playbook_draft(
  'aa280000-0000-4000-8000-000000000001','monthly_care',%L,1,
  'b1280000-0000-4000-8000-000000000004','Stale',null,
  '[{"family_code":"monthly_review","title":"Monthly Review","instructions":null,
    "schedule_type":"monthly","first_due_offset_days":0,
    "completion_evidence_required":true,"responsible_role":"owner","display_order":1}]'::jsonb,
  '[]'::jsonb)$sql$,(select playbook_key from playbook_created)),
  '40001','SERVICE_PLAYBOOK_STALE_VERSION','stale draft replacement fails explicitly');
select ok((select replayed from public.replace_service_delivery_playbook_draft(
  'aa280000-0000-4000-8000-000000000001','monthly_care',
  (select playbook_key from playbook_created),1,
  'b1280000-0000-4000-8000-000000000003','Monthly Care Delivery',
  'Repeatable monthly delivery with one Client approval.',
  '[{"family_code":"monthly_review","title":"Monthly Review",
    "instructions":"Record the completed monthly review.","schedule_type":"monthly",
    "first_due_offset_days":0,"completion_evidence_required":true,
    "responsible_role":"owner","display_order":1}]'::jsonb,
  '[{"family_code":"approve_content","kind":"approval",
    "title":"Approve monthly content","instructions":"Review and approve the monthly content.",
    "channel":"email","sensitivity":"standard","first_due_offset_days":2,
    "responsible_role":"owner","display_order":1}]'::jsonb)),
  'exact replacement replay returns its immutable result');

create temporary table playbook_active on commit drop as
select * from public.activate_service_delivery_playbook_version(
  'aa280000-0000-4000-8000-000000000001','monthly_care',
  (select playbook_key from playbook_created),2,
  'b1280000-0000-4000-8000-000000000005'
);
select is((select playbook_state from playbook_active),
  'active'::public.service_delivery_playbook_state,'activation is authoritative');
select is((select playbook_revision from playbook_active),3::bigint,
  'activation advances revision');
select ok((select replayed from public.activate_service_delivery_playbook_version(
  'aa280000-0000-4000-8000-000000000001','monthly_care',
  (select playbook_key from playbook_created),2,
  'b1280000-0000-4000-8000-000000000005')),'activation replays exactly');
select throws_ok(format($sql$select * from public.activate_service_delivery_playbook_version(
  'aa280000-0000-4000-8000-000000000001','monthly_care',%L,2,
  'b1280000-0000-4000-8000-000000000006')$sql$,
  (select playbook_key from playbook_created)),
  '40001','SERVICE_PLAYBOOK_STALE_VERSION','stale activation fails before state inference');
select throws_ok(format($sql$select * from public.replace_service_delivery_playbook_draft(
  'aa280000-0000-4000-8000-000000000001','monthly_care',%L,3,
  'b1280000-0000-4000-8000-000000000007','Mutated Active',null,
  '[{"family_code":"monthly_review","title":"Monthly Review","instructions":null,
    "schedule_type":"monthly","first_due_offset_days":0,
    "completion_evidence_required":true,"responsible_role":"owner","display_order":1}]'::jsonb,
  '[]'::jsonb)$sql$,(select playbook_key from playbook_created)),
  '55000','SERVICE_PLAYBOOK_VERSION_IMMUTABLE','active content cannot be replaced');
reset role;
select throws_ok($$update public.service_delivery_playbook_versions
  set name='Direct mutation' where state='active'$$,
  '55000','SERVICE_PLAYBOOK_VERSION_IMMUTABLE','direct active-version mutation is rejected');
select throws_ok($$delete from public.service_delivery_playbook_obligation_templates$$,
  '55000','SERVICE_PLAYBOOK_TEMPLATE_IMMUTABLE','active templates cannot be deleted');

create temporary table playbook_clock on commit drop as
select public.client_service_effective_date(
  'aa280000-0000-4000-8000-000000000001',pg_catalog.statement_timestamp()
) as local_today;
grant select on playbook_clock to authenticated;
set local request.jwt.claim.sub='ab280000-0000-4000-8000-000000000002';
set local role authenticated;
create temporary table provider_playbook on commit drop as
select * from public.get_service_delivery_playbooks(
  'aa280000-0000-4000-8000-000000000001','monthly_care'
) where playbook_state='active';
create temporary table playbook_options on commit drop as
select * from public.get_service_delivery_playbook_application_options(
  'aa280000-0000-4000-8000-000000000001','monthly_care',
  (select playbook_key from provider_playbook),100
);
select ok((select eligible_clients::text !~
  '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
  from playbook_options),'application options expose no raw UUIDs');
select ok((select eligible_owners::text !~
  '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
  from playbook_options),'owner options expose no raw UUIDs');

create temporary table playbook_applied on commit drop as
select * from public.apply_service_delivery_playbook(
  'aa280000-0000-4000-8000-000000000001','monthly_care',
  (select playbook_key from provider_playbook),3,
  (select value->>'client_key' from playbook_options,
    lateral pg_catalog.jsonb_array_elements(eligible_clients)
    where value->>'name'='Atomic Client'),
  (select value->>'owner_key' from playbook_options,
    lateral pg_catalog.jsonb_array_elements(eligible_owners)
    where value->>'display_name'='Client Owner'),
  (select local_today from playbook_clock),
  'b1280000-0000-4000-8000-000000000008'
);
select is((select client_service_status from playbook_applied),'active',
  'atomic application activates the Client Service');
select is((select obligation_count from playbook_applied),1,
  'atomic application creates the configured obligation');
select is((select request_count from playbook_applied),1,
  'atomic application creates the configured Request');
select matches((select application_key from playbook_applied),'^msp1_[0-9a-f]{64}$',
  'application returns only an opaque key');
select ok((select replayed from public.apply_service_delivery_playbook(
  'aa280000-0000-4000-8000-000000000001','monthly_care',
  (select playbook_key from provider_playbook),3,
  (select value->>'client_key' from playbook_options,
    lateral pg_catalog.jsonb_array_elements(eligible_clients)
    where value->>'name'='Atomic Client'),
  (select value->>'owner_key' from playbook_options,
    lateral pg_catalog.jsonb_array_elements(eligible_owners)
    where value->>'display_name'='Client Owner'),
  (select local_today from playbook_clock),
  'b1280000-0000-4000-8000-000000000008')),'application replays exactly');
select throws_ok(format($sql$select * from public.apply_service_delivery_playbook(
  'aa280000-0000-4000-8000-000000000001','monthly_care',%L,3,%L,%L,
  (select local_today from playbook_clock)+1,
  'b1280000-0000-4000-8000-000000000008')$sql$,
  (select playbook_key from provider_playbook),
  (select value->>'client_key' from playbook_options,
    lateral pg_catalog.jsonb_array_elements(eligible_clients)
    where value->>'name'='Atomic Client'),
  (select value->>'owner_key' from playbook_options,
    lateral pg_catalog.jsonb_array_elements(eligible_owners)
    where value->>'display_name'='Client Owner')),
  '55000','SERVICE_PLAYBOOK_OPERATION_CONFLICT','changed application replay conflicts');
select throws_ok(format($sql$select * from public.apply_service_delivery_playbook(
  'aa280000-0000-4000-8000-000000000001','monthly_care',%L,3,%L,%L,
  (select local_today from playbook_clock),
  'b1280000-0000-4000-8000-000000000009')$sql$,
  (select playbook_key from provider_playbook),
  (select value->>'client_key' from playbook_options,
    lateral pg_catalog.jsonb_array_elements(eligible_clients)
    where value->>'name'='Atomic Client'),
  (select value->>'owner_key' from playbook_options,
    lateral pg_catalog.jsonb_array_elements(eligible_owners)
    where value->>'display_name'='Client Owner')),
  '23505','SERVICE_PLAYBOOK_ALREADY_APPLIED','a second application is rejected');
reset role;

select is((select count(*) from public.client_services
  where organization_id='aa280000-0000-4000-8000-000000000001'
    and client_id='ae280000-0000-4000-8000-000000000001'),1::bigint,
  'application creates exactly one Client Service');
select is((select count(*) from public.service_obligations
  where organization_id='aa280000-0000-4000-8000-000000000001'),1::bigint,
  'application creates exactly one obligation');
select is((select count(*) from public.client_requests
  where organization_id='aa280000-0000-4000-8000-000000000001'
    and source_system='atlas.playbook'),1::bigint,
  'application creates one exact-lineage Request');
select is((select count(distinct source_reference) from public.client_requests
  where organization_id='aa280000-0000-4000-8000-000000000001'
    and source_system='atlas.playbook'),1::bigint,
  'Playbook Request source lineage is unique');
select is((select count(*) from public.service_delivery_playbook_application_obligations),
  1::bigint,'obligation lineage is exact');
select is((select count(*) from public.service_delivery_playbook_application_requests),
  1::bigint,'Request lineage is exact');
select is((select count(*) from public.service_delivery_playbook_applications),
  1::bigint,'application evidence is singular');
select is((select count(*) from public.service_delivery_playbook_operations
  where operation_id in (
    'b1280000-0000-4000-8000-000000000004',
    'b1280000-0000-4000-8000-000000000006',
    'b1280000-0000-4000-8000-000000000007',
    'b1280000-0000-4000-8000-000000000009'
  )),0::bigint,'stale, immutable, and duplicate losers leave no Playbook operations');
select throws_ok($$delete from public.service_delivery_playbook_applications$$,
  '55000','SERVICE_PLAYBOOK_EVIDENCE_IMMUTABLE','application evidence cannot be deleted');
select throws_ok($$delete from public.service_delivery_playbook_operations$$,
  '55000','SERVICE_PLAYBOOK_EVIDENCE_IMMUTABLE','operation evidence cannot be deleted');

-- An independently scoped operator must roll back every child aggregate and ledger.
set local request.jwt.claim.sub='ab280000-0000-4000-8000-000000000003';
set local role authenticated;
create temporary table scope_provider_playbook on commit drop as
select * from public.get_service_delivery_playbooks(
  'aa280000-0000-4000-8000-000000000001','monthly_care'
) where playbook_state='active';
create temporary table scope_options on commit drop as
select * from public.get_service_delivery_playbook_application_options(
  'aa280000-0000-4000-8000-000000000001','monthly_care',
  (select playbook_key from scope_provider_playbook),100
);
select throws_ok(format($sql$select * from public.apply_service_delivery_playbook(
  'aa280000-0000-4000-8000-000000000001','monthly_care',%L,3,%L,%L,
  (select local_today from playbook_clock),
  'b1280000-0000-4000-8000-00000000000a')$sql$,
  (select playbook_key from scope_provider_playbook),
  (select value->>'client_key' from scope_options,
    lateral pg_catalog.jsonb_array_elements(eligible_clients)
    where value->>'name'='Scope Client'),
  (select value->>'owner_key' from scope_options,
    lateral pg_catalog.jsonb_array_elements(eligible_owners)
    where value->>'display_name'='Client Owner')),
  '42501','NOT_AUTHORIZED','Request-bearing application requires client_requests scope');
reset role;
select is((select count(*) from public.client_services
  where client_id='ae280000-0000-4000-8000-000000000002'),0::bigint,
  'missing Request scope rolls back the Client Service');
select is((select count(*) from public.service_delivery_playbook_operations
  where operation_id='b1280000-0000-4000-8000-00000000000a'),0::bigint,
  'missing Request scope leaves no outer operation residue');
select is((select count(*) from public.client_service_operations as operation
  join public.client_services as service on service.id=operation.client_service_id
  where service.client_id='ae280000-0000-4000-8000-000000000002'),0::bigint,
  'missing Request scope leaves no child operation residue');

set local request.jwt.claim.sub='ab280000-0000-4000-8000-000000000001';
set local role authenticated;
create temporary table client_relationship on commit drop as
select * from public.get_client_managed_relationships();
select lives_ok(format($sql$select * from public.revoke_managed_service_relationship(
  %L,'b1280000-0000-4000-8000-00000000000c',1)$sql$,
  (select relationship_key from client_relationship)),
  'Client Owner revokes the relationship authoritatively');
set local request.jwt.claim.sub='ab280000-0000-4000-8000-000000000002';
set local role authenticated;
select throws_ok(format($sql$select * from public.apply_service_delivery_playbook(
  'aa280000-0000-4000-8000-000000000001','monthly_care',%L,3,%L,%L,
  (select local_today from playbook_clock),
  'b1280000-0000-4000-8000-00000000000b')$sql$,
  (select playbook_key from provider_playbook),
  (select value->>'client_key' from playbook_options,
    lateral pg_catalog.jsonb_array_elements(eligible_clients)
    where value->>'name'='Revoked Client'),
  (select value->>'owner_key' from playbook_options,
    lateral pg_catalog.jsonb_array_elements(eligible_owners)
    where value->>'display_name'='Client Owner')),
  '42501','NOT_AUTHORIZED','revoked managed assignment denies application');
reset role;
select is((select count(*) from public.client_services
  where client_id='ae280000-0000-4000-8000-000000000003'),0::bigint,
  'revoked application leaves no Client Service residue');
select is((select count(*) from public.service_delivery_playbook_operations
  where operation_id='b1280000-0000-4000-8000-00000000000b'),0::bigint,
  'revoked application leaves no operation residue');

set local request.jwt.claim.sub='ab280000-0000-4000-8000-000000000001';
set local role authenticated;
select throws_ok($$select * from public.get_service_delivery_playbooks(
  'aa280000-0000-4000-8000-000000000003','monthly_care')$$,
  '42501','NOT_AUTHORIZED','wrong Organization fails closed');
reset role;

select * from finish();
rollback;

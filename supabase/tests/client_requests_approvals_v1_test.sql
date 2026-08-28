begin;
create extension if not exists pgtap;
select no_plan();

-- Exact aggregate taxonomy and closed persistence boundary.
select enum_has_labels('public', 'client_request_kind',
  array['information','asset','document','approval','confirmation'],
  'Request kinds are the constrained V1 set');
select enum_has_labels('public', 'client_request_state',
  array['requested','received','resolved','canceled'],
  'Request states are the constrained V1 lifecycle');
select enum_has_labels('public', 'client_request_channel',
  array['email','phone','meeting','other'],
  'external communication channels are constrained');
select enum_has_labels('public', 'client_request_sensitivity',
  array['standard','restricted'],
  'Request sensitivity is standard or restricted');
select enum_has_labels('public', 'client_request_response_outcome',
  array['approved','changes_requested','declined','acknowledged',
    'provided','incomplete','not_available'],
  'response outcomes are exact and kind-constrained');
select has_table('public', 'client_requests', 'Request aggregate exists');
select has_table('public', 'client_request_events', 'immutable transition evidence exists');
select has_table('public', 'client_request_operations', 'immutable replay evidence exists');
select has_trigger('public', 'client_requests', 'client_requests_guard_mutation',
  'Request mutations require the command boundary');
select has_trigger('public', 'client_request_events',
  'client_request_events_reject_mutation', 'event evidence is immutable');
select has_trigger('public', 'client_request_operations',
  'client_request_operations_reject_mutation', 'operation evidence is immutable');
select has_table('public', 'client_action_notification_receipts',
  'notification receipt state exists outside workflow truth');
select has_table('public', 'client_action_notification_receipt_events',
  'notification receipt transitions retain immutable evidence');
select has_table('public', 'client_action_notification_operations',
  'notification commands retain replay evidence');
select has_trigger('public', 'client_action_notification_receipts',
  'client_action_notification_receipts_guard',
  'notification receipt state requires the command boundary');
select has_trigger('public', 'client_action_notification_receipt_events',
  'client_action_notification_receipt_events_reject_mutation',
  'notification receipt events are immutable');
select fk_ok('public', 'client_requests', array['organization_id','client_id'],
  'public', 'clients', array['organization_id','id'],
  'Request Client lineage is tenant-safe');
select fk_ok('public', 'client_requests',
  array['managed_assignment_id','managed_relationship_id',
    'provider_organization_id','organization_id'],
  'public', 'managed_service_operator_assignments',
  array['id','relationship_id','provider_organization_id','client_organization_id'],
  'delegated Request lineage is exact');
select fk_ok('public', 'client_request_operations',
  array['organization_id','client_request_id','client_request_event_id'],
  'public', 'client_request_events',
  array['organization_id','client_request_id','id'],
  'operation evidence has exact event lineage');
select table_privs_are('public', private_table, application_role, array[]::text[],
  application_role || ' has no direct ' || private_table || ' privileges')
from (values ('client_requests'), ('client_request_events'),
  ('client_request_operations'), ('client_action_notification_receipts'),
  ('client_action_notification_receipt_events'),
  ('client_action_notification_operations')) as private_tables(private_table)
cross join (values ('anon'), ('authenticated'), ('service_role'))
  as application_roles(application_role);
select policies_are('public', private_table, array[]::text[],
  private_table || ' has no permissive RLS policy')
from (values ('client_requests'), ('client_request_events'),
  ('client_request_operations'), ('client_action_notification_receipts'),
  ('client_action_notification_receipt_events'),
  ('client_action_notification_operations')) as private_tables(private_table);
select function_privs_are('public', public_function, argument_types,
  'authenticated', array['EXECUTE'], public_function || ' is an RPC boundary')
from (values
  ('create_client_request', array['uuid','uuid','client_request_kind','text',
    'text','uuid','uuid','client_request_channel','date',
    'client_request_sensitivity','uuid','text','text','uuid']::text[]),
  ('transition_client_request', array['uuid','text','text',
    'client_request_response_outcome','text','uuid','bigint']::text[]),
  ('get_client_request_360', array['uuid','uuid','integer']::text[]),
  ('get_client_request_focus', array['uuid','text']::text[]),
  ('get_client_request_attention', array['uuid','integer']::text[]),
  ('get_managed_client_request_portfolio', array['integer']::text[]),
  ('enter_managed_client_request_portfolio_item', array['text']::text[])
  ,('get_client_action_notifications', array['uuid','integer']::text[])
  ,('transition_client_action_notification',
    array['uuid','text','text','uuid','bigint']::text[])
  ,('enter_client_action_notification_destination',
    array['uuid','text']::text[])
) as functions(public_function, argument_types);
select ok(not pg_catalog.has_function_privilege('authenticated', private_function,
  'EXECUTE'), private_function || ' remains private')
from (values
  ('public.resolve_client_request_actor_context(uuid)'),
  ('public.client_request_key(uuid,uuid,uuid)'),
  ('public.client_request_command_fingerprint(jsonb)'),
  ('public.guard_client_request_mutation()')
  ,('public.client_action_notification_candidates(uuid)')
  ,('public.client_action_notification_key(uuid,uuid,uuid,text)')
  ,('public.client_action_notification_command_fingerprint(jsonb)')
  ,('public.lock_client_action_notification_authority(uuid,uuid,text,uuid,uuid)')
  ,('public.lock_client_action_notification_source(uuid,uuid,uuid,text,uuid)')
) as private_functions(private_function);
select throws_ok($$select public.canonical_client_request_text(
  U&'Approve\200Bnow',200,true)$$,
  '22023','CLIENT_REQUEST_INVALID_INPUT',
  'Unicode format controls are rejected before Request persistence');
select throws_ok($$select public.canonical_client_request_text(
  'password=do-not-store-this',200,true)$$,
  '22023','CLIENT_REQUEST_INVALID_INPUT',
  'credential-like text is rejected before Request persistence');

-- Provider, two managed Clients, two operators, and Client-side actors.
insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
values
  ('d7100000-0000-4000-8000-000000000001','request-provider@example.com','x','{}',now(),now()),
  ('d7100000-0000-4000-8000-000000000002','request-other@example.com','x','{}',now(),now()),
  ('d7100000-0000-4000-8000-000000000003','request-client-owner@example.com','x','{}',now(),now()),
  ('d7100000-0000-4000-8000-000000000004','request-client-user@example.com','x','{}',now(),now());

insert into public.organizations(id,name,timezone,timezone_confirmed,status) values
  ('d7200000-0000-4000-8000-000000000001','304 Request Provider','America/New_York',true,'active'),
  ('d7200000-0000-4000-8000-000000000002','Managed Request Client','America/New_York',true,'active'),
  ('d7200000-0000-4000-8000-000000000003','Other Request Client','UTC',true,'active');

insert into public.organization_memberships(id,organization_id,user_id,role,status) values
  ('d7300000-0000-4000-8000-000000000001','d7200000-0000-4000-8000-000000000001','d7100000-0000-4000-8000-000000000001','owner','active'),
  ('d7300000-0000-4000-8000-000000000002','d7200000-0000-4000-8000-000000000001','d7100000-0000-4000-8000-000000000002','salesperson','active'),
  ('d7300000-0000-4000-8000-000000000003','d7200000-0000-4000-8000-000000000002','d7100000-0000-4000-8000-000000000003','owner','active'),
  ('d7300000-0000-4000-8000-000000000004','d7200000-0000-4000-8000-000000000002','d7100000-0000-4000-8000-000000000004','salesperson','active'),
  ('d7310000-0000-4000-8000-000000000001','d7200000-0000-4000-8000-000000000002','d7100000-0000-4000-8000-000000000001','administrator','archived'),
  ('d7310000-0000-4000-8000-000000000002','d7200000-0000-4000-8000-000000000002','d7100000-0000-4000-8000-000000000002','salesperson','archived');

insert into public.profiles(id,display_name,normalized_email,active_organization_id,
  active_managed_service_assignment_id,status) values
  ('d7100000-0000-4000-8000-000000000001','Request Provider','request-provider@example.com','d7200000-0000-4000-8000-000000000002',null,'active'),
  ('d7100000-0000-4000-8000-000000000002','Other Provider','request-other@example.com','d7200000-0000-4000-8000-000000000002',null,'active'),
  ('d7100000-0000-4000-8000-000000000003','Client Owner','request-client-owner@example.com','d7200000-0000-4000-8000-000000000002',null,'active'),
  ('d7100000-0000-4000-8000-000000000004','Client User','request-client-user@example.com','d7200000-0000-4000-8000-000000000002',null,'active');

insert into public.clients(id,organization_id,name,normalized_name,status) values
  ('d7400000-0000-4000-8000-000000000001','d7200000-0000-4000-8000-000000000002','Main Business','main business','active'),
  ('d7400000-0000-4000-8000-000000000002','d7200000-0000-4000-8000-000000000003','Hidden Business','hidden business','active');

insert into public.managed_service_relationships(
  id,provider_organization_id,client_organization_id,scopes,status
) values ('d7500000-0000-4000-8000-000000000001',
  'd7200000-0000-4000-8000-000000000001',
  'd7200000-0000-4000-8000-000000000002',
  array['client_requests']::public.managed_service_scope[],'active');
insert into public.managed_service_operator_assignments(
  id,relationship_id,provider_organization_id,client_organization_id,
  operator_user_id,provider_membership_id,execution_membership_id,
  effective_role,scopes,status
) values
  ('d7600000-0000-4000-8000-000000000001','d7500000-0000-4000-8000-000000000001',
    'd7200000-0000-4000-8000-000000000001','d7200000-0000-4000-8000-000000000002',
    'd7100000-0000-4000-8000-000000000001','d7300000-0000-4000-8000-000000000001',
    'd7310000-0000-4000-8000-000000000001','administrator',
    array['client_requests']::public.managed_service_scope[],'active'),
  ('d7600000-0000-4000-8000-000000000002','d7500000-0000-4000-8000-000000000001',
    'd7200000-0000-4000-8000-000000000001','d7200000-0000-4000-8000-000000000002',
    'd7100000-0000-4000-8000-000000000002','d7300000-0000-4000-8000-000000000002',
    'd7310000-0000-4000-8000-000000000002','salesperson',
    array['client_requests']::public.managed_service_scope[],'active');
update public.profiles set active_managed_service_assignment_id =
  case id when 'd7100000-0000-4000-8000-000000000001' then 'd7600000-0000-4000-8000-000000000001'::uuid
    when 'd7100000-0000-4000-8000-000000000002' then 'd7600000-0000-4000-8000-000000000002'::uuid end
where id in ('d7100000-0000-4000-8000-000000000001','d7100000-0000-4000-8000-000000000002');

create temporary table request_test_keys(label text primary key, request_key text);
grant select, insert, update on request_test_keys to authenticated;
create temporary table notification_test_keys(
  label text primary key, notification_key text
);
grant select, insert, update on notification_test_keys to authenticated;

set local role authenticated;
select set_config('request.jwt.claim.sub','d7100000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claim.role','authenticated',true);

insert into request_test_keys
select 'approval', request_key from public.create_client_request(
  'd7200000-0000-4000-8000-000000000002',
  'd7400000-0000-4000-8000-000000000001','approval',
  U&'\FF21pprove website copy', 'Review the attached copy in the agreed external channel.',
  'd7310000-0000-4000-8000-000000000001',null,'email',
  pg_catalog.timezone('America/New_York',pg_catalog.statement_timestamp())::date - 1,
  'restricted',null,'playbook','website-copy-v1',
  'd7700000-0000-4000-8000-000000000001');
reset role;
select is((select title from public.client_requests where source_reference='website-copy-v1'),
  'Approve website copy', 'Request title is NFKC normalized before persistence');
select is((select provider_organization_id from public.client_requests
  where source_reference='website-copy-v1'),
  'd7200000-0000-4000-8000-000000000001'::uuid,
  'provider Organization lineage is persisted');
select is((select managed_assignment_id from public.client_requests
  where source_reference='website-copy-v1'),
  'd7600000-0000-4000-8000-000000000001'::uuid,
  'individual provider operator lineage is persisted');
set local role authenticated;
select set_config('request.jwt.claim.sub','d7100000-0000-4000-8000-000000000002',true);
select throws_ok(format($sql$select * from public.transition_client_request(
  'd7200000-0000-4000-8000-000000000002',%L,'cancel_request',null,null,
  'd7700000-0000-4000-8000-000000000099',1)$sql$,
  (select request_key from public.get_client_request_360(
    'd7200000-0000-4000-8000-000000000002',
    'd7400000-0000-4000-8000-000000000001',100)
    where title='Restricted request')),
  '42501','NOT_AUTHORIZED',
  'redacted provider lineage cannot mutate a restricted Request');
select set_config('request.jwt.claim.sub','d7100000-0000-4000-8000-000000000001',true);
select is((select replayed from public.create_client_request(
  'd7200000-0000-4000-8000-000000000002',
  'd7400000-0000-4000-8000-000000000001','approval',
  U&'\FF21pprove website copy', 'Review the attached copy in the agreed external channel.',
  'd7310000-0000-4000-8000-000000000001',null,'email',
  pg_catalog.timezone('America/New_York',pg_catalog.statement_timestamp())::date - 1,
  'restricted',null,'playbook','website-copy-v1',
  'd7700000-0000-4000-8000-000000000001')), true,
  'exact create replay returns the first result');
select throws_ok(format($sql$select * from public.create_client_request(
  'd7200000-0000-4000-8000-000000000002','d7400000-0000-4000-8000-000000000001',
  'approval','Changed title','Review the attached copy in the agreed external channel.',
  'd7310000-0000-4000-8000-000000000001',null,'email',
  pg_catalog.timezone('America/New_York',pg_catalog.statement_timestamp())::date - 1,
  'restricted',null,'playbook','website-copy-v1','d7700000-0000-4000-8000-000000000001')$sql$),
  '23505','CLIENT_REQUEST_OPERATION_CONFLICT','changed create replay conflicts');
select throws_ok(format($sql$select * from public.create_client_request(
  'd7200000-0000-4000-8000-000000000002','d7400000-0000-4000-8000-000000000001',
  'approval','Duplicate source','Same exact source lineage.',
  'd7310000-0000-4000-8000-000000000001',null,'email',null,
  'standard',null,'playbook','website-copy-v1','d7700000-0000-4000-8000-000000000002')$sql$),
  '23505','CLIENT_REQUEST_SOURCE_CONFLICT','duplicate exact source lineage is rejected');

insert into request_test_keys
select 'manual_one', request_key from public.create_client_request(
  'd7200000-0000-4000-8000-000000000002','d7400000-0000-4000-8000-000000000001',
  'information','Confirm business hours','Provide current opening hours.',
  'd7310000-0000-4000-8000-000000000001',null,'phone',null,'standard',null,
  null,null,'d7700000-0000-4000-8000-000000000003');
insert into request_test_keys
select 'manual_two', request_key from public.create_client_request(
  'd7200000-0000-4000-8000-000000000002','d7400000-0000-4000-8000-000000000001',
  'information','Confirm holiday hours','Provide holiday opening hours.',
  'd7310000-0000-4000-8000-000000000001',null,'meeting',null,'standard',null,
  null,null,'d7700000-0000-4000-8000-000000000004');
reset role;
select is((select count(*) from public.client_requests where source_system is null),
  2::bigint, 'unrelated manual Requests coexist');
set local role authenticated;
select set_config('request.jwt.claim.sub','d7100000-0000-4000-8000-000000000001',true);
select results_eq($$select queue_code,urgency_code,evaluation_complete
  from public.get_client_request_attention('d7200000-0000-4000-8000-000000000002',100)
  where title='Approve website copy'$$,
  $$values ('waiting_on_client'::text,'urgent'::text,true)$$,
  'overdue REQUESTED projects urgent Waiting on Client using Organization local date');
select ok((select bool_and(evaluated_request_count=3 and not is_truncated)
  from public.get_client_request_attention('d7200000-0000-4000-8000-000000000002',100)),
  'Command Center projection reports complete Request evaluation metadata');
select ok((select bool_and(is_truncated and not evaluation_complete)
  from public.get_client_request_attention('d7200000-0000-4000-8000-000000000002',1)),
  'truncated Request attention never claims complete evaluation');

select throws_ok(format($sql$select * from public.transition_client_request(
  'd7200000-0000-4000-8000-000000000002',%L,'record_response','approved',null,
  'd7700000-0000-4000-8000-000000000005',2)$sql$,
  (select request_key from request_test_keys where label='approval')),
  '40001','CLIENT_REQUEST_STALE_VERSION','stale expected Request version fails safely');
select throws_ok(format($sql$select * from public.transition_client_request(
  'd7200000-0000-4000-8000-000000000002',%L,'record_response','provided',null,
  'd7700000-0000-4000-8000-000000000006',1)$sql$,
  (select request_key from request_test_keys where label='approval')),
  '55000','CLIENT_REQUEST_INVALID_TRANSITION',
  'approval Request rejects an information-family response outcome');

-- Client Owner/Admin can read safely and record a response in their own Organization.
reset role;
update public.profiles set active_managed_service_assignment_id=null
  where id='d7100000-0000-4000-8000-000000000003';
set local role authenticated;
select set_config('request.jwt.claim.sub','d7100000-0000-4000-8000-000000000003',true);
update request_test_keys set request_key=(select request_key
  from public.get_client_request_360('d7200000-0000-4000-8000-000000000002',
    'd7400000-0000-4000-8000-000000000001',100)
  where title='Approve website copy') where label='approval';
select results_eq($$select title,detail_redacted from public.get_client_request_360(
  'd7200000-0000-4000-8000-000000000002','d7400000-0000-4000-8000-000000000001',100)
  where title='Approve website copy'$$,
  $$values ('Approve website copy'::text,false)$$,
  'Client Owner receives the safe restricted response projection');
select results_eq(format($sql$select request_state::text,request_version,
  can_record_response,can_resolve,can_cancel from public.get_client_request_focus(
  'd7200000-0000-4000-8000-000000000002',%L)$sql$,
  (select request_key from request_test_keys where label='approval')),
  $$values ('requested'::text,1::bigint,true,false,false)$$,
  'opaque focus projects only Client-side response capability');
select is((select count(*) from public.get_client_action_notifications(
  'd7200000-0000-4000-8000-000000000002',100)
  where notification_key is not null),3::bigint,
  'Client Owner receives one exact Request notification per immutable requested event');
select ok((select bool_and(
    family='client_request_awaiting_response'
    and notification_state='unread' and notification_version=1
    and title='Client Request needs your response'
    and destination_kind='client_request'
    and destination_key ~ '^msp1_[0-9a-f]{64}$'
    and notification_key ~ '^msp1_[0-9a-f]{64}$'
    and correlation_key ~ '^msp1_[0-9a-f]{64}$'
    and evaluation_complete and not is_truncated)
  from public.get_client_action_notifications(
    'd7200000-0000-4000-8000-000000000002',100)
  where notification_key is not null),
  'Client Request notifications expose only fixed safe copy and opaque destinations');
select is((select count(distinct notification_key) from
  public.get_client_action_notifications(
    'd7200000-0000-4000-8000-000000000002',100)),3::bigint,
  'exact source event lineage cannot duplicate a notification');
insert into notification_test_keys
select 'client_request',notification_key
from public.get_client_action_notifications(
  'd7200000-0000-4000-8000-000000000002',100)
where notification_key is not null order by notification_key limit 1;
select results_eq(format($sql$select notification_state,notification_version,replayed
  from public.transition_client_action_notification(
    'd7200000-0000-4000-8000-000000000002',%L,'read',
    'd7800000-0000-4000-8000-000000000001',1)$sql$,
  (select notification_key from notification_test_keys where label='client_request')),
  $$values ('read'::text,2::bigint,false)$$,
  'Client Owner records terminal read evidence');
select results_eq(format($sql$select notification_state,notification_version,replayed
  from public.transition_client_action_notification(
    'd7200000-0000-4000-8000-000000000002',%L,'read',
    'd7800000-0000-4000-8000-000000000001',1)$sql$,
  (select notification_key from notification_test_keys where label='client_request')),
  $$values ('read'::text,2::bigint,true)$$,
  'exact notification command replay returns established evidence');
select throws_ok(format($sql$select * from public.transition_client_action_notification(
  'd7200000-0000-4000-8000-000000000002',%L,'dismiss',
  'd7800000-0000-4000-8000-000000000001',1)$sql$,
  (select notification_key from notification_test_keys where label='client_request')),
  '23505','CLIENT_ACTION_NOTIFICATION_OPERATION_CONFLICT',
  'changed notification replay conflicts');
select throws_ok(format($sql$select * from public.transition_client_action_notification(
  'd7200000-0000-4000-8000-000000000002',%L,'dismiss',
  'd7800000-0000-4000-8000-000000000002',1)$sql$,
  (select notification_key from notification_test_keys where label='client_request')),
  '40001','CLIENT_ACTION_NOTIFICATION_STALE_VERSION',
  'stale notification version fails without evidence');
select results_eq(format($sql$select notification_state,notification_version,replayed
  from public.transition_client_action_notification(
    'd7200000-0000-4000-8000-000000000002',%L,'dismiss',
    'd7800000-0000-4000-8000-000000000003',2)$sql$,
  (select notification_key from notification_test_keys where label='client_request')),
  $$values ('dismissed'::text,3::bigint,false)$$,
  'read awareness may be terminally dismissed');
select is((select count(*) from public.get_client_action_notifications(
    'd7200000-0000-4000-8000-000000000002',100)
    where notification_key=(select notification_key from notification_test_keys
      where label='client_request')),0::bigint,
  'dismissal removes only awareness and not the underlying Request');
select results_eq(format($sql$select request_state::text,replayed from public.transition_client_request(
  'd7200000-0000-4000-8000-000000000002',%L,'record_response','approved',
  'Approved after review.','d7700000-0000-4000-8000-000000000007',1)$sql$,
  (select request_key from request_test_keys where label='approval')),
  $$values ('received'::text,false)$$,
  'Client Owner records an authorized response');
select results_eq($$select queue_code,reason from public.get_client_request_attention(
  'd7200000-0000-4000-8000-000000000002',100)
  where title='Approve website copy'$$,
  $$values ('human_review_required'::text,'Client response requires human review'::text)$$,
  'RECEIVED projects Human Review Required');
select throws_ok(format($sql$select * from public.transition_client_request(
  'd7200000-0000-4000-8000-000000000002',%L,'resolve_request',null,null,
  'd7700000-0000-4000-8000-000000000008',2)$sql$,
  (select request_key from request_test_keys where label='approval')),
  '22023','CLIENT_REQUEST_INVALID_INPUT',
  'Client-side actor cannot resolve a Request');

select set_config('request.jwt.claim.sub','d7100000-0000-4000-8000-000000000004',true);
select throws_ok($$select * from public.get_client_request_360(
  'd7200000-0000-4000-8000-000000000002','d7400000-0000-4000-8000-000000000001',100)$$,
  '42501','NOT_AUTHORIZED','ordinary Client user receives no global Request visibility');

-- Provider review resolves the aggregate; active attention disappears but history remains.
select set_config('request.jwt.claim.sub','d7100000-0000-4000-8000-000000000001',true);
select results_eq($$select family,title,destination_kind,notification_state
  from public.get_client_action_notifications(
    'd7200000-0000-4000-8000-000000000002',100)$$,
  $$values ('client_response_received'::text,'Client response received'::text,
    'client_request'::text,'unread'::text)$$,
  'exact assigned provider operator receives the Client response notification');
insert into notification_test_keys
select 'provider_response',notification_key
from public.get_client_action_notifications(
  'd7200000-0000-4000-8000-000000000002',100)
where family='client_response_received';
select throws_ok($$select * from public.get_client_action_notifications(
  'd7200000-0000-4000-8000-000000000001',100)$$,
  '42501','NOT_AUTHORIZED',
  'provider cannot substitute an unselected Organization parameter');
update request_test_keys set request_key=(select request_key
  from public.get_client_request_360('d7200000-0000-4000-8000-000000000002',
    'd7400000-0000-4000-8000-000000000001',100)
  where title='Approve website copy') where label='approval';
select results_eq(format($sql$select request_state::text,replayed from public.transition_client_request(
  'd7200000-0000-4000-8000-000000000002',%L,'resolve_request',null,null,
  'd7700000-0000-4000-8000-000000000009',2)$sql$,
  (select request_key from request_test_keys where label='approval')),
  $$values ('resolved'::text,false)$$,
  'provider operator resolves a reviewed response');
select throws_ok(format($sql$select * from public.transition_client_action_notification(
  'd7200000-0000-4000-8000-000000000002',%L,'read',
  'd7800000-0000-4000-8000-000000000004',1)$sql$,
  (select notification_key from notification_test_keys where label='provider_response')),
  '42501','NOT_AUTHORIZED',
  'terminal Request state rejects stale awareness without receipt evidence');
select results_eq(format($sql$select request_state::text,replayed from public.transition_client_request(
  'd7200000-0000-4000-8000-000000000002',%L,'resolve_request',null,null,
  'd7700000-0000-4000-8000-000000000009',2)$sql$,
  (select request_key from request_test_keys where label='approval')),
  $$values ('resolved'::text,true)$$,
  'exact resolve replay is safe');
select throws_ok(format($sql$select * from public.transition_client_request(
  'd7200000-0000-4000-8000-000000000002',%L,'resolve_request',null,null,
  'd7700000-0000-4000-8000-000000000009',3)$sql$,
  (select request_key from request_test_keys where label='approval')),
  '23505','CLIENT_REQUEST_OPERATION_CONFLICT','changed transition replay conflicts');
select is((select count(*) from public.get_client_request_attention(
  'd7200000-0000-4000-8000-000000000002',100)
  where title='Approve website copy'),0::bigint,
  'RESOLVED Request no longer emits active attention');
reset role;
select is((select count(*) from public.client_request_events as event
  join public.client_requests as request on request.id=event.client_request_id
  where request.source_reference='website-copy-v1'),3::bigint,
  'REQUESTED, RECEIVED, and RESOLVED history remains immutable');
select is((select count(*) from public.client_request_operations as operation
  join public.client_requests as request on request.id=operation.client_request_id
  where request.source_reference='website-copy-v1'),3::bigint,
  'each successful command has exactly one operation evidence row');
set local role authenticated;
select set_config('request.jwt.claim.sub','d7100000-0000-4000-8000-000000000001',true);

select results_eq(format($sql$select request_state::text from public.transition_client_request(
  'd7200000-0000-4000-8000-000000000002',%L,'cancel_request',null,null,
  'd7700000-0000-4000-8000-000000000010',1)$sql$,
  (select request_key from request_test_keys where label='manual_one')),
  $$values ('canceled'::text)$$, 'REQUESTED may transition directly to CANCELED');
select is((select count(*) from public.get_client_request_attention(
  'd7200000-0000-4000-8000-000000000002',100) where title='Confirm business hours'),
  0::bigint, 'CANCELED Request emits no active attention');

-- Provider Portfolio reads all and only active, assigned client_requests scope.
reset role;
update public.profiles set active_organization_id='d7200000-0000-4000-8000-000000000001',
  active_managed_service_assignment_id=null
  where id='d7100000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config('request.jwt.claim.sub','d7100000-0000-4000-8000-000000000001',true);
select results_eq($$select distinct managed_client_name
  from public.get_managed_client_request_portfolio(100)$$,
  $$values ('Managed Request Client'::text)$$,
  'Portfolio is bounded to selected provider and exact assigned relationships');
select ok((select bool_and(evaluated_relationship_count=1
  and evaluated_request_count=1 and evaluation_complete)
  from public.get_managed_client_request_portfolio(100)),
  'Portfolio completeness incorporates the supported Request queue');
select throws_ok($$select * from public.enter_managed_client_request_portfolio_item(
  'msp1_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa')$$,
  '42501','NOT_AUTHORIZED','forged Portfolio Request references fail coarsely');
select results_eq(format($sql$select destination_kind from
  public.enter_managed_client_request_portfolio_item(%L)$sql$,
  (select request_key from request_test_keys where label='manual_two')),
  $$values ('client_request'::text)$$,
  'Portfolio entry atomically selects the exact current Request destination');
reset role;
select is((select active_managed_service_assignment_id from public.profiles
  where id='d7100000-0000-4000-8000-000000000001'),
  'd7600000-0000-4000-8000-000000000001'::uuid,
  'Portfolio entry records the authoritative managed assignment');
select is((select active_organization_id from public.profiles
  where id='d7100000-0000-4000-8000-000000000001'),
  'd7200000-0000-4000-8000-000000000002'::uuid,
  'Portfolio entry selects the managed Client Organization');

-- Wrong selected Organization and revocation fail closed, including exact replay.
update public.profiles set active_organization_id='d7200000-0000-4000-8000-000000000003'
  where id='d7100000-0000-4000-8000-000000000003';
set local role authenticated;
select set_config('request.jwt.claim.sub','d7100000-0000-4000-8000-000000000003',true);
select throws_ok($$select * from public.get_client_request_attention(
  'd7200000-0000-4000-8000-000000000002',100)$$,
  '42501','NOT_AUTHORIZED','wrong selected Organization is denied');

reset role;
update public.profiles set active_organization_id='d7200000-0000-4000-8000-000000000002',
  active_managed_service_assignment_id='d7600000-0000-4000-8000-000000000001'
  where id='d7100000-0000-4000-8000-000000000001';
update public.managed_service_operator_assignments set status='revoked',
  version=version+1,revoked_at=pg_catalog.transaction_timestamp()
  where id='d7600000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config('request.jwt.claim.sub','d7100000-0000-4000-8000-000000000001',true);
select throws_ok($$select * from public.get_client_request_attention(
  'd7200000-0000-4000-8000-000000000002',100)$$,
  '42501','NOT_AUTHORIZED','assignment revocation immediately blocks reads');
select throws_ok(format($sql$select * from public.transition_client_request(
  'd7200000-0000-4000-8000-000000000002',%L,'resolve_request',null,null,
  'd7700000-0000-4000-8000-000000000009',2)$sql$,
  (select request_key from request_test_keys where label='approval')),
  '42501','NOT_AUTHORIZED','revocation blocks even an exact historical replay');
reset role;
select is((select count(*) from public.client_request_operations),6::bigint,
  'failed stale, conflict, outcome, authority, and revoked commands leave no orphan operations');

select throws_ok($$update public.client_request_events set event_type='canceled'$$,
  '55000','CLIENT_REQUEST_EVIDENCE_IMMUTABLE','event evidence cannot be rewritten');
select throws_ok($$delete from public.client_request_operations$$,
  '55000','CLIENT_REQUEST_EVIDENCE_IMMUTABLE','operation evidence cannot be deleted');
select throws_ok($$update public.client_action_notification_receipt_events
  set event_type='dismissed'$$,
  '55000','CLIENT_ACTION_NOTIFICATION_EVIDENCE_IMMUTABLE',
  'notification receipt history cannot be rewritten');
select is((select count(*) from public.client_action_notification_operations),
  2::bigint,
  'conflict and stale notification attempts leave no loser operation evidence');
select throws_ok($$update public.client_requests set title='Rewritten' where state='resolved'$$,
  '55000','CLIENT_REQUEST_MUTATION_REQUIRES_COMMAND','aggregate cannot bypass commands');
select is((select count(*) from public.client_requests
  where organization_id='d7200000-0000-4000-8000-000000000003'),0::bigint,
  'no cross-Organization Request residue was created');

select * from finish();
rollback;

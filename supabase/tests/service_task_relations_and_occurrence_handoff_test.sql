begin;
create extension if not exists pgtap;
select no_plan();

-- Schema, taxonomy, idempotency evidence, and public-function security.
select has_index('public','tasks','tasks_one_active_service_occurrence_per_org_idx',
  'active occurrence handoff uniqueness exists');
select has_trigger('public','tasks','tasks_guard_service_occurrence_lineage',
  'service occurrence relation immutability is schema guarded');
select has_function('public','create_task_from_service_occurrence',
  array['uuid','uuid','uuid','text','text','text','uuid','timestamp with time zone'],
  'dedicated occurrence handoff RPC exists');
select has_function('public','get_service_occurrence_task_assignee_options',
  array['uuid','uuid'],'narrow occurrence assignee options RPC exists');
select function_privs_are('public','create_task_from_service_occurrence',
  array['uuid','uuid','uuid','text','text','text','uuid','timestamp with time zone'],
  'authenticated',array['EXECUTE'],'authenticated may call handoff RPC');
select function_privs_are('public','create_task_from_service_occurrence',
  array['uuid','uuid','uuid','text','text','text','uuid','timestamp with time zone'],
  'service_role',array[]::text[],'service role receives no handoff authority');
select function_privs_are('public','get_service_occurrence_task_assignee_options',
  array['uuid','uuid'],'authenticated',array['EXECUTE'],
  'authenticated may call narrow options RPC');
select is((select prosecdef from pg_catalog.pg_proc where oid=
  'public.create_task_from_service_occurrence(uuid,uuid,uuid,text,text,text,uuid,timestamptz)'::regprocedure),
  true,'handoff RPC is SECURITY DEFINER');
select is((select proconfig from pg_catalog.pg_proc where oid=
  'public.create_task_from_service_occurrence(uuid,uuid,uuid,text,text,text,uuid,timestamptz)'::regprocedure),
  array['search_path=""']::text[],'handoff RPC has empty search path');
select ok(pg_catalog.strpos(pg_catalog.pg_get_constraintdef(
  (select oid from pg_catalog.pg_constraint where conrelid='public.tasks'::regclass
    and conname='tasks_origin_check')),'service_occurrence')>0,
  'Task origin check includes service_occurrence');
select ok(pg_catalog.strpos(pg_catalog.pg_get_constraintdef(
  (select oid from pg_catalog.pg_constraint where conrelid='public.tasks'::regclass
    and conname='tasks_related_entity_pair_check')),'service_obligation_occurrence')>0,
  'Task relation check includes all service relation taxonomy');
select ok(pg_catalog.strpos(pg_catalog.pg_get_constraintdef(
  (select oid from pg_catalog.pg_constraint where conrelid='public.task_operations'::regclass
    and conname='task_operations_operation_type_check')),'create_from_service_occurrence')>0,
  'Task operation taxonomy includes occurrence handoff');
select policies_are('storage','objects',array['artwork_asset_intakes_exact_insert'],
  'Storage policy inventory remains unchanged');

insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
select ('c3c00000-0000-4000-8000-'||pg_catalog.lpad(n::text,12,'0'))::uuid,
  'g3c-'||n||'@example.com','x','{}'::jsonb,now(),now()
from pg_catalog.generate_series(1,10) as n;
insert into public.organizations(id,name,timezone,status) values
 ('c3c10000-0000-4000-8000-000000000001','G3C Primary','America/New_York','active'),
 ('c3c10000-0000-4000-8000-000000000002','G3C Foreign','America/New_York','active');
insert into public.organization_memberships(id,organization_id,user_id,role,status) values
 ('c3c20000-0000-4000-8000-000000000001','c3c10000-0000-4000-8000-000000000001','c3c00000-0000-4000-8000-000000000001','owner','active'),
 ('c3c20000-0000-4000-8000-000000000002','c3c10000-0000-4000-8000-000000000001','c3c00000-0000-4000-8000-000000000002','administrator','active'),
 ('c3c20000-0000-4000-8000-000000000003','c3c10000-0000-4000-8000-000000000001','c3c00000-0000-4000-8000-000000000003','sales_manager','active'),
 ('c3c20000-0000-4000-8000-000000000004','c3c10000-0000-4000-8000-000000000001','c3c00000-0000-4000-8000-000000000004','salesperson','active'),
 ('c3c20000-0000-4000-8000-000000000005','c3c10000-0000-4000-8000-000000000001','c3c00000-0000-4000-8000-000000000005','finance','active'),
 ('c3c20000-0000-4000-8000-000000000006','c3c10000-0000-4000-8000-000000000001','c3c00000-0000-4000-8000-000000000006','designer','active'),
 ('c3c20000-0000-4000-8000-000000000007','c3c10000-0000-4000-8000-000000000001','c3c00000-0000-4000-8000-000000000007','advertiser','active'),
 ('c3c20000-0000-4000-8000-000000000008','c3c10000-0000-4000-8000-000000000001','c3c00000-0000-4000-8000-000000000008','owner','archived'),
 ('c3c20000-0000-4000-8000-000000000009','c3c10000-0000-4000-8000-000000000001','c3c00000-0000-4000-8000-000000000009','administrator','active'),
 ('c3c20000-0000-4000-8000-000000000010','c3c10000-0000-4000-8000-000000000002','c3c00000-0000-4000-8000-000000000010','owner','active');
insert into public.profiles(id,display_name,normalized_email,active_organization_id,status)
select user_row.id,'G3C '||row_number() over(order by user_row.id),user_row.email,
  case when user_row.id='c3c00000-0000-4000-8000-000000000010' then
    'c3c10000-0000-4000-8000-000000000002'::uuid
  else 'c3c10000-0000-4000-8000-000000000001'::uuid end,
  case when user_row.id='c3c00000-0000-4000-8000-000000000009'
    then 'archived'::public.record_status else 'active'::public.record_status end
from auth.users as user_row where user_row.id::text like 'c3c%';

insert into public.service_definitions(id,organization_id,code,name,status) values
 ('c3c30000-0000-4000-8000-000000000001','c3c10000-0000-4000-8000-000000000001','g3c_service','G3C Service','active');
insert into public.clients(id,organization_id,name,normalized_name,status,primary_account_owner_membership_id) values
 ('c3c40000-0000-4000-8000-000000000001','c3c10000-0000-4000-8000-000000000001','Owned Client','owned client','active','c3c20000-0000-4000-8000-000000000004'),
 ('c3c40000-0000-4000-8000-000000000002','c3c10000-0000-4000-8000-000000000001','Other Client','other client','active',null);
insert into public.client_services(id,organization_id,client_id,service_definition_id,status,primary_owner_membership_id,started_on,ended_on) values
 ('c3c50000-0000-4000-8000-000000000001','c3c10000-0000-4000-8000-000000000001','c3c40000-0000-4000-8000-000000000001','c3c30000-0000-4000-8000-000000000001','active','c3c20000-0000-4000-8000-000000000001',current_date-30,null),
 ('c3c50000-0000-4000-8000-000000000002','c3c10000-0000-4000-8000-000000000001','c3c40000-0000-4000-8000-000000000002','c3c30000-0000-4000-8000-000000000001','draft',null,null,null);
insert into public.service_obligations(id,organization_id,client_service_id,code,title,status,schedule_type,anchor_on) values
 ('c3c60000-0000-4000-8000-000000000001','c3c10000-0000-4000-8000-000000000001','c3c50000-0000-4000-8000-000000000001','weekly_report','Weekly Report','active','weekly',current_date-14),
 ('c3c60000-0000-4000-8000-000000000002','c3c10000-0000-4000-8000-000000000001','c3c50000-0000-4000-8000-000000000002','draft_report','Draft Report','draft','one_time',current_date);
insert into public.service_obligation_occurrences(
  id,organization_id,service_obligation_id,client_service_id,scheduled_on,status,
  obligation_code_snapshot,obligation_title_snapshot,schedule_type_snapshot,
  anchor_on_snapshot,satisfied_at,waived_at
) values
 ('c3c70000-0000-4000-8000-000000000001','c3c10000-0000-4000-8000-000000000001','c3c60000-0000-4000-8000-000000000001','c3c50000-0000-4000-8000-000000000001',current_date-7,'open','weekly_report','Weekly Report','weekly',current_date-14,null,null),
 ('c3c70000-0000-4000-8000-000000000002','c3c10000-0000-4000-8000-000000000001','c3c60000-0000-4000-8000-000000000001','c3c50000-0000-4000-8000-000000000001',current_date-14,'satisfied','weekly_report','Weekly Report','weekly',current_date-14,now(),null),
 ('c3c70000-0000-4000-8000-000000000003','c3c10000-0000-4000-8000-000000000001','c3c60000-0000-4000-8000-000000000001','c3c50000-0000-4000-8000-000000000001',current_date-21,'waived','weekly_report','Weekly Report','weekly',current_date-14,null,now()),
 ('c3c70000-0000-4000-8000-000000000004','c3c10000-0000-4000-8000-000000000001','c3c60000-0000-4000-8000-000000000001','c3c50000-0000-4000-8000-000000000001',current_date,'open','weekly_report','Weekly Report','weekly',current_date-14,null,null),
 ('c3c70000-0000-4000-8000-000000000005','c3c10000-0000-4000-8000-000000000001','c3c60000-0000-4000-8000-000000000001','c3c50000-0000-4000-8000-000000000001',current_date+7,'open','weekly_report','Weekly Report','weekly',current_date-14,null,null);

-- Exact role-projected relation authority. Task possession is not involved.
select ok(public.task_read_relation_permitted('c3c10000-0000-4000-8000-000000000001','c3c20000-0000-4000-8000-000000000001','owner','client','c3c40000-0000-4000-8000-000000000002'),'Owner sees Client');
select ok(public.task_read_relation_permitted('c3c10000-0000-4000-8000-000000000001','c3c20000-0000-4000-8000-000000000003','sales_manager','client_service','c3c50000-0000-4000-8000-000000000002'),'Sales Manager sees draft Client Service');
select ok(not public.task_read_relation_permitted('c3c10000-0000-4000-8000-000000000001','c3c20000-0000-4000-8000-000000000005','finance','client_service','c3c50000-0000-4000-8000-000000000002'),'Finance cannot see draft Client Service');
select ok(public.task_read_relation_permitted('c3c10000-0000-4000-8000-000000000001','c3c20000-0000-4000-8000-000000000005','finance','client','c3c40000-0000-4000-8000-000000000002'),'Finance sees permitted Client identity');
select ok(public.task_read_relation_permitted('c3c10000-0000-4000-8000-000000000001','c3c20000-0000-4000-8000-000000000004','salesperson','service_obligation','c3c60000-0000-4000-8000-000000000001'),'account-owning Salesperson sees active Obligation');
select ok(not public.task_read_relation_permitted('c3c10000-0000-4000-8000-000000000001','c3c20000-0000-4000-8000-000000000004','salesperson','service_obligation','c3c60000-0000-4000-8000-000000000002'),'Salesperson cannot see unowned draft Obligation');
select ok(public.task_read_relation_permitted('c3c10000-0000-4000-8000-000000000001','c3c20000-0000-4000-8000-000000000003','sales_manager','service_obligation_occurrence','c3c70000-0000-4000-8000-000000000001'),'Sales Manager has G3B occurrence visibility');
select ok(public.task_read_relation_permitted('c3c10000-0000-4000-8000-000000000001','c3c20000-0000-4000-8000-000000000004','salesperson','service_obligation_occurrence','c3c70000-0000-4000-8000-000000000001'),'account-owning Salesperson has G3B occurrence visibility');
select ok(not public.task_read_relation_permitted('c3c10000-0000-4000-8000-000000000001','c3c20000-0000-4000-8000-000000000005','finance','service_obligation_occurrence','c3c70000-0000-4000-8000-000000000001'),'Finance denied occurrence relation');
select ok(not public.task_read_relation_permitted('c3c10000-0000-4000-8000-000000000001','c3c20000-0000-4000-8000-000000000006','designer','client','c3c40000-0000-4000-8000-000000000001'),'Designer denied service relations');
select ok(not public.task_read_relation_permitted('c3c10000-0000-4000-8000-000000000001','c3c20000-0000-4000-8000-000000000007','advertiser','client','c3c40000-0000-4000-8000-000000000001'),'external role denied service relations');

set local role authenticated;
select set_config('request.jwt.claim.sub','c3c00000-0000-4000-8000-000000000001',true);
select throws_ok($$select * from public.get_task_relation_options('c3c10000-0000-4000-8000-000000000001','service_obligation_occurrence',100)$$,'22023','TASK_INVALID_INPUT','generic selector excludes Occurrences');
select results_eq($$select relation_type,display_label from public.get_task_relation_options('c3c10000-0000-4000-8000-000000000001','client',100) order by display_label$$,$$values ('client'::text,'Other Client'::text),('client'::text,'Owned Client'::text)$$,'Client selector is bounded, deterministic, and safely labeled');
select is((select count(*) from public.get_task_relation_options('c3c10000-0000-4000-8000-000000000001','client_service',1)),1::bigint,'new selector limit is enforced');
select ok(not exists(select 1 from public.get_task_relation_options('c3c10000-0000-4000-8000-000000000001','service_obligation',100) where display_label ~* '[0-9a-f]{8}-[0-9a-f]{4}'),'selector never falls back to UUID labels');

select throws_ok($$select * from public.create_task('c3c10000-0000-4000-8000-000000000001','c3c80000-0000-4000-8000-000000000001','Generic occurrence',null,'normal',null,null,'service_obligation_occurrence','c3c70000-0000-4000-8000-000000000001')$$,'22023','TASK_RELATION_INVALID','generic create cannot relate an Occurrence');
create temporary table g3c_handoff as select * from public.create_task_from_service_occurrence(
 'c3c10000-0000-4000-8000-000000000001','c3c80000-0000-4000-8000-000000000002','c3c70000-0000-4000-8000-000000000001','Deliberate weekly handoff',null,'normal',null,null);
reset role;
select results_eq($$select origin,related_entity_type,source_attention_key is null,due_at is null,assignee_membership_id is null from public.tasks where id=(select task_id from g3c_handoff)$$,$$values ('service_occurrence'::text,'service_obligation_occurrence'::text,true,true,true)$$,'handoff fields are deliberate and lineage is exact');
select is((select count(*) from public.task_events where task_id=(select task_id from g3c_handoff) and event_type='created'),1::bigint,'first success creates one event');
select is((select count(*) from public.task_operations where task_id=(select task_id from g3c_handoff) and operation_type='create_from_service_occurrence'),1::bigint,'first success creates one Task operation');

set local role authenticated;
select set_config('request.jwt.claim.sub','c3c00000-0000-4000-8000-000000000001',true);
select ok((select replayed from public.create_task_from_service_occurrence('c3c10000-0000-4000-8000-000000000001','c3c80000-0000-4000-8000-000000000002','c3c70000-0000-4000-8000-000000000001','Deliberate weekly handoff',null,'normal',null,null)),'exact handoff replay returns stored result');
select throws_ok($$select * from public.create_task_from_service_occurrence('c3c10000-0000-4000-8000-000000000001','c3c80000-0000-4000-8000-000000000002','c3c70000-0000-4000-8000-000000000001','Changed request')$$,'55000','TASK_OPERATION_CONFLICT','changed operation reuse conflicts');
select throws_ok($$select * from public.create_task_from_service_occurrence('c3c10000-0000-4000-8000-000000000001','c3c80000-0000-4000-8000-000000000003','c3c70000-0000-4000-8000-000000000001','Second active handoff')$$,'55000','TASK_SERVICE_OCCURRENCE_ALREADY_ACTIVE','different operation cannot create second active handoff');
select throws_ok(format($q$select * from public.update_task_relation('c3c10000-0000-4000-8000-000000000001',%L,'c3c80000-0000-4000-8000-000000000004',null,null)$q$,(select task_id from g3c_handoff)),'55000','TASK_SERVICE_OCCURRENCE_RELATION_IMMUTABLE','occurrence provenance cannot be cleared');
select throws_ok(format($q$select * from public.assign_task('c3c10000-0000-4000-8000-000000000001',%L,'c3c80000-0000-4000-8000-000000000005','c3c20000-0000-4000-8000-000000000003')$q$,(select task_id from g3c_handoff)),'22023','TASK_ASSIGNEE_INVALID','handoff cannot be assigned to Sales Manager');
select lives_ok(format($q$select * from public.assign_task('c3c10000-0000-4000-8000-000000000001',%L,'c3c80000-0000-4000-8000-000000000006','c3c20000-0000-4000-8000-000000000002')$q$,(select task_id from g3c_handoff)),'handoff may be assigned to active Administrator');
select results_eq(
  $$select has_active_task_handoff,active_handoff_task_id,active_handoff_task_status,active_handoff_task_title,active_handoff_assignee_display_name from public.get_service_obligation_occurrences('c3c10000-0000-4000-8000-000000000001','c3c60000-0000-4000-8000-000000000001','open',100) where service_obligation_occurrence_id='c3c70000-0000-4000-8000-000000000001'$$,
  $$select true,(select task_id from g3c_handoff),'open'::text,'Deliberate weekly handoff'::text,'G3C 2'::text$$,
  'occurrence projection returns only the active handoff identity, state, title, and human-readable assignee'
);
select ok((select not has_active_task_handoff and active_handoff_task_id is null and active_handoff_task_status is null and active_handoff_task_title is null and active_handoff_assignee_display_name is null from public.get_service_obligation_occurrences('c3c10000-0000-4000-8000-000000000001','c3c60000-0000-4000-8000-000000000001','open',100) where service_obligation_occurrence_id='c3c70000-0000-4000-8000-000000000004'),'occurrence projection represents no active handoff with one exact null tuple');
select results_eq($$select role::text from public.get_service_occurrence_task_assignee_options('c3c10000-0000-4000-8000-000000000001','c3c70000-0000-4000-8000-000000000001') order by role$$,$$values ('administrator'::text),('owner'::text)$$,'narrow options include only active Profile Owner/Admin targets');
select is((select summary_text from public.get_task_history('c3c10000-0000-4000-8000-000000000001',(select task_id from g3c_handoff),100) where event_type='created'),'Task created for a service occurrence.','history gives safe occurrence provenance');
select ok((select related_display_label='Weekly Report — '||to_char(current_date-7,'YYYY-MM-DD') and origin='service_occurrence' from public.get_tasks('c3c10000-0000-4000-8000-000000000001','active',100) where task_id=(select task_id from g3c_handoff)),'Task read returns safe occurrence label and origin');
select is((select count(*) from public.get_task_operational_follow_up('c3c10000-0000-4000-8000-000000000001',100) where task_id=(select task_id from g3c_handoff)),0::bigint,'service occurrence origin alone does not create F6A follow-up');

select lives_ok(format($q$select * from public.complete_task('c3c10000-0000-4000-8000-000000000001',%L,'c3c80000-0000-4000-8000-000000000007')$q$,(select task_id from g3c_handoff)),'handoff Task completes independently');
select ok((select not has_active_task_handoff and active_handoff_task_id is null from public.get_service_obligation_occurrences('c3c10000-0000-4000-8000-000000000001','c3c60000-0000-4000-8000-000000000001','open',100) where service_obligation_occurrence_id='c3c70000-0000-4000-8000-000000000001'),'terminal Task is no longer projected as an active handoff');
reset role;
select is((select status from public.service_obligation_occurrences where id='c3c70000-0000-4000-8000-000000000001'),'open','Task completion leaves Occurrence open');
set local role authenticated;
select set_config('request.jwt.claim.sub','c3c00000-0000-4000-8000-000000000002',true);
create temporary table g3c_rehandoff as select * from public.create_task_from_service_occurrence('c3c10000-0000-4000-8000-000000000001','c3c80000-0000-4000-8000-000000000008','c3c70000-0000-4000-8000-000000000001','Second deliberate handoff',null,'high','c3c20000-0000-4000-8000-000000000001',null);
select lives_ok($$select * from public.satisfy_service_obligation_occurrence('c3c10000-0000-4000-8000-000000000001','c3c70000-0000-4000-8000-000000000001','c3c90000-0000-4000-8000-000000000001','Evidence recorded separately.')$$,'Occurrence may become satisfied while Task remains active');
reset role;
select is((select status from public.tasks where id=(select task_id from g3c_rehandoff)),'open','Occurrence satisfaction leaves Task active');

set local role authenticated;
select set_config('request.jwt.claim.sub','c3c00000-0000-4000-8000-000000000001',true);
select throws_ok($$select * from public.create_task_from_service_occurrence('c3c10000-0000-4000-8000-000000000001','c3c80000-0000-4000-8000-000000000009','c3c70000-0000-4000-8000-000000000002','Satisfied handoff')$$,'55000','TASK_SERVICE_OCCURRENCE_NOT_OPEN','satisfied Occurrence rejects handoff');
select throws_ok($$select * from public.create_task_from_service_occurrence('c3c10000-0000-4000-8000-000000000001','c3c80000-0000-4000-8000-000000000010','c3c70000-0000-4000-8000-000000000003','Waived handoff')$$,'55000','TASK_SERVICE_OCCURRENCE_NOT_OPEN','waived Occurrence rejects handoff');
select throws_ok($$select * from public.create_task_from_service_occurrence('c3c10000-0000-4000-8000-000000000001','c3c80000-0000-4000-8000-000000000011','c3c70000-0000-4000-8000-000000000004','Bad assignee',null,'normal','c3c20000-0000-4000-8000-000000000008')$$,'22023','TASK_ASSIGNEE_INVALID','inactive Membership target is denied');
select throws_ok($$select * from public.create_task_from_service_occurrence('c3c10000-0000-4000-8000-000000000001','c3c80000-0000-4000-8000-000000000012','c3c70000-0000-4000-8000-000000000005','Bad Profile',null,'normal','c3c20000-0000-4000-8000-000000000009')$$,'22023','TASK_ASSIGNEE_INVALID','inactive Profile target is denied');
reset role;
select is((select count(*) from public.task_operations where operation_id in ('c3c80000-0000-4000-8000-000000000009','c3c80000-0000-4000-8000-000000000010','c3c80000-0000-4000-8000-000000000011','c3c80000-0000-4000-8000-000000000012')),0::bigint,'failed handoffs consume no operation IDs');

set local role authenticated;
select set_config('request.jwt.claim.sub','c3c00000-0000-4000-8000-000000000001',true);
select throws_ok($$select * from public.create_task('c3c10000-0000-4000-8000-000000000001','c3cb0000-0000-4000-8000-000000000001','Hidden-domain assignment',null,'normal','c3c20000-0000-4000-8000-000000000006',null,'client','c3c40000-0000-4000-8000-000000000001')$$,'22023','TASK_ASSIGNEE_INVALID','new Phase G relation cannot be assigned to a target without independent visibility');
create temporary table g3c_cancel_handoff as select * from public.create_task_from_service_occurrence('c3c10000-0000-4000-8000-000000000001','c3cb0000-0000-4000-8000-000000000002','c3c70000-0000-4000-8000-000000000004','Cancel independently');
select lives_ok(format($q$select * from public.cancel_task('c3c10000-0000-4000-8000-000000000001',%L,'c3cb0000-0000-4000-8000-000000000003')$q$,(select task_id from g3c_cancel_handoff)),'handoff Task cancels independently');
reset role;
select is((select status from public.service_obligation_occurrences where id='c3c70000-0000-4000-8000-000000000004'),'open','Task cancellation leaves Occurrence open');
set local role authenticated;
select set_config('request.jwt.claim.sub','c3c00000-0000-4000-8000-000000000001',true);
create temporary table g3c_waive_handoff as select * from public.create_task_from_service_occurrence('c3c10000-0000-4000-8000-000000000001','c3cb0000-0000-4000-8000-000000000004','c3c70000-0000-4000-8000-000000000005','Waive independently','Separate human work','normal',null,null);
select lives_ok($$select * from public.waive_service_obligation_occurrence('c3c10000-0000-4000-8000-000000000001','c3c70000-0000-4000-8000-000000000005','c3cb0000-0000-4000-8000-000000000005','Occurrence waived separately.')$$,'Occurrence waiver succeeds independently');
reset role;
select is((select status from public.tasks where id=(select task_id from g3c_waive_handoff)),'open','Occurrence waiver leaves Task active');

set local role authenticated;
select set_config('request.jwt.claim.sub','c3c00000-0000-4000-8000-000000000003',true);
select throws_ok($$select * from public.create_task_from_service_occurrence('c3c10000-0000-4000-8000-000000000001','c3ca0000-0000-4000-8000-000000000001','c3c70000-0000-4000-8000-000000000004','Manager denied')$$,'42501','NOT_AUTHORIZED','Sales Manager cannot create handoff');
select throws_ok($$select * from public.get_service_occurrence_task_assignee_options('c3c10000-0000-4000-8000-000000000001','c3c70000-0000-4000-8000-000000000004')$$,'42501','NOT_AUTHORIZED','Sales Manager cannot load handoff assignees');
select set_config('request.jwt.claim.sub','c3c00000-0000-4000-8000-000000000004',true);
select throws_ok($$select * from public.create_task_from_service_occurrence('c3c10000-0000-4000-8000-000000000001','c3ca0000-0000-4000-8000-000000000002','c3c70000-0000-4000-8000-000000000004','Sales denied')$$,'42501','NOT_AUTHORIZED','Salesperson cannot create handoff');
select set_config('request.jwt.claim.sub','c3c00000-0000-4000-8000-000000000005',true);
select throws_ok($$select * from public.create_task_from_service_occurrence('c3c10000-0000-4000-8000-000000000001','c3ca0000-0000-4000-8000-000000000003','c3c70000-0000-4000-8000-000000000004','Finance denied')$$,'42501','NOT_AUTHORIZED','Finance cannot create handoff');
select set_config('request.jwt.claim.sub','c3c00000-0000-4000-8000-000000000006',true);
select throws_ok($$select * from public.create_task_from_service_occurrence('c3c10000-0000-4000-8000-000000000001','c3ca0000-0000-4000-8000-000000000004','c3c70000-0000-4000-8000-000000000004','Designer denied')$$,'42501','NOT_AUTHORIZED','Designer cannot create handoff');
select set_config('request.jwt.claim.sub','c3c00000-0000-4000-8000-000000000007',true);
select throws_ok($$select * from public.create_task_from_service_occurrence('c3c10000-0000-4000-8000-000000000001','c3ca0000-0000-4000-8000-000000000005','c3c70000-0000-4000-8000-000000000004','External denied')$$,'42501','NOT_AUTHORIZED','external actor cannot create handoff');

reset role;
select * from finish();
rollback;

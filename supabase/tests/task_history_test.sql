begin;
create extension if not exists pgtap;
select plan(39);

select has_function('public','get_task_history',array['uuid','uuid','integer'],
  'Task-history RPC exists');
select is(pg_catalog.pg_get_function_arguments(
  'public.get_task_history(uuid,uuid,integer)'::regprocedure),
  'p_org_id uuid, p_task_id uuid, p_limit integer DEFAULT 100',
  'Task-history signature is exact');
select is(pg_catalog.pg_get_function_result(
  'public.get_task_history(uuid,uuid,integer)'::regprocedure),
  'TABLE(event_type text, actor_display_name text, occurred_at timestamp with time zone, summary_text text, field_name text, previous_display_value text, new_display_value text)',
  'Task-history schema is normalized and minimal');
select is_definer('public','get_task_history',array['uuid','uuid','integer'],
  'Task-history RPC is SECURITY DEFINER');
select is((select pg_catalog.pg_get_userbyid(proowner) from pg_catalog.pg_proc
  where oid='public.get_task_history(uuid,uuid,integer)'::regprocedure),
  'postgres','Task-history owner is postgres');
select is((select proconfig from pg_catalog.pg_proc
  where oid='public.get_task_history(uuid,uuid,integer)'::regprocedure),
  array['search_path=""']::text[],'Task-history search path is empty');
select is((select provolatile from pg_catalog.pg_proc
  where oid='public.get_task_history(uuid,uuid,integer)'::regprocedure),
  's'::"char",'Task-history RPC is STABLE');
select ok(not has_function_privilege('public',
  'public.get_task_history(uuid,uuid,integer)','execute'),
  'PUBLIC cannot execute Task history');
select function_privs_are('public','get_task_history',array['uuid','uuid','integer'],
  'anon',array[]::text[],'anon cannot execute Task history');
select function_privs_are('public','get_task_history',array['uuid','uuid','integer'],
  'authenticated',array['EXECUTE'],'authenticated can execute Task history');
select function_privs_are('public','get_task_history',array['uuid','uuid','integer'],
  'service_role',array[]::text[],'service role cannot execute Task history');
select ok(pg_catalog.pg_get_function_result('public.get_task_history(uuid,uuid,integer)'::regprocedure)
  !~* '(event_id|membership_id|organization_id|operation_id|json|relation_id|attention)',
  'returned schema exposes no internal IDs or raw JSON');

insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
select ('f5a00000-0000-0000-0000-'||pg_catalog.lpad(n::text,12,'0'))::uuid,
  'f5-history-'||n||'@example.com','x','{}',pg_catalog.now(),pg_catalog.now()
from pg_catalog.generate_series(1,8) as n;
insert into public.organizations(id,name,status) values
 ('f5a10000-0000-0000-0000-000000000001','F5 History','active'),
 ('f5a10000-0000-0000-0000-000000000002','F5 History Foreign','active');
insert into public.profiles(id,display_name,normalized_email,active_organization_id,status)
select ('f5a00000-0000-0000-0000-'||pg_catalog.lpad(n::text,12,'0'))::uuid,
  case n when 1 then 'Owner One' when 2 then 'Admin Two' when 3 then 'Finance Three'
    when 4 then 'Manager Four' when 5 then 'Designer Five' when 6 then 'Sales Six'
    when 7 then 'Advertiser Seven' else 'Former Member' end,
  'f5-history-'||n||'@example.com','f5a10000-0000-0000-0000-000000000001',
  case when n=8 then 'archived' else 'active' end::public.record_status
from pg_catalog.generate_series(1,8) as n;
insert into public.organization_memberships(id,organization_id,user_id,role,status) values
 ('f5a20000-0000-0000-0000-000000000001','f5a10000-0000-0000-0000-000000000001','f5a00000-0000-0000-0000-000000000001','owner','active'),
 ('f5a20000-0000-0000-0000-000000000002','f5a10000-0000-0000-0000-000000000001','f5a00000-0000-0000-0000-000000000002','administrator','active'),
 ('f5a20000-0000-0000-0000-000000000003','f5a10000-0000-0000-0000-000000000001','f5a00000-0000-0000-0000-000000000003','finance','active'),
 ('f5a20000-0000-0000-0000-000000000004','f5a10000-0000-0000-0000-000000000001','f5a00000-0000-0000-0000-000000000004','sales_manager','active'),
 ('f5a20000-0000-0000-0000-000000000005','f5a10000-0000-0000-0000-000000000001','f5a00000-0000-0000-0000-000000000005','designer','active'),
 ('f5a20000-0000-0000-0000-000000000006','f5a10000-0000-0000-0000-000000000001','f5a00000-0000-0000-0000-000000000006','salesperson','active'),
 ('f5a20000-0000-0000-0000-000000000007','f5a10000-0000-0000-0000-000000000001','f5a00000-0000-0000-0000-000000000007','advertiser','active'),
 ('f5a20000-0000-0000-0000-000000000008','f5a10000-0000-0000-0000-000000000001','f5a00000-0000-0000-0000-000000000008','salesperson','archived');
insert into public.advertisers(id,organization_id,name,normalized_name,category,status) values
 ('f5a30000-0000-0000-0000-000000000001','f5a10000-0000-0000-0000-000000000001','Acme Market','acme market','Retail','active');
insert into public.campaigns(id,organization_id,name,territory,product_type,currency,
 publication_date,sales_deadline,artwork_deadline,proof_deadline,print_deadline,
 mailing_quantity,estimated_printing_cost_cents,estimated_postage_cost_cents,
 configured_slot_count,standard_slot_price_cents,category_exclusivity_enabled,status) values
 ('f5a40000-0000-0000-0000-000000000001','f5a10000-0000-0000-0000-000000000001','Autumn Atlas','North','Postcard','USD','2090-06-01','2090-01-01','2090-02-01','2090-03-01','2090-04-01',1000,100,100,1,100,false,'selling');
insert into public.opportunities(id,organization_id,advertiser_id,campaign_id,assigned_membership_id,stage) values
 ('f5a50000-0000-0000-0000-000000000001','f5a10000-0000-0000-0000-000000000001','f5a30000-0000-0000-0000-000000000001','f5a40000-0000-0000-0000-000000000001','f5a20000-0000-0000-0000-000000000006','reserved');
insert into public.payment_receipts(id,organization_id,advertiser_id,gross_amount_cents,currency,
 received_at,payment_method,recorded_by_membership_id) values
 ('f5a60000-0000-0000-0000-000000000001','f5a10000-0000-0000-0000-000000000001','f5a30000-0000-0000-0000-000000000001',1000,'USD','2026-08-08','ach','f5a20000-0000-0000-0000-000000000003');
insert into public.tasks(id,organization_id,title,status,priority,assignee_membership_id,
 created_by_membership_id,related_entity_type,related_entity_id,origin,created_at,updated_at) values
 ('f5a70000-0000-0000-0000-000000000001','f5a10000-0000-0000-0000-000000000001','Visible history','open','high','f5a20000-0000-0000-0000-000000000006','f5a20000-0000-0000-0000-000000000001','campaign','f5a40000-0000-0000-0000-000000000001','manual','2026-08-08','2026-08-08'),
 ('f5a70000-0000-0000-0000-000000000002','f5a10000-0000-0000-0000-000000000001','Hidden finance history','open','normal','f5a20000-0000-0000-0000-000000000004','f5a20000-0000-0000-0000-000000000001','payment_receipt','f5a60000-0000-0000-0000-000000000001','manual','2026-08-08','2026-08-08');

insert into public.task_events(id,organization_id,task_id,actor_membership_id,event_type,
 previous_values,new_values,created_at) values
 ('f5ae0000-0000-0000-0000-000000000001','f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001','f5a20000-0000-0000-0000-000000000008','created',null,'{"status":"open"}','2026-08-08 00:01+00'),
 ('f5ae0000-0000-0000-0000-000000000002','f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001','f5a20000-0000-0000-0000-000000000001','started','{"status":"open"}','{"status":"in_progress"}','2026-08-08 00:02+00'),
 ('f5ae0000-0000-0000-0000-000000000003','f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001','f5a20000-0000-0000-0000-000000000001','returned_to_open','{"status":"in_progress"}','{"status":"open"}','2026-08-08 00:03+00'),
 ('f5ae0000-0000-0000-0000-000000000004','f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001','f5a20000-0000-0000-0000-000000000001','completed','{"status":"open"}','{"status":"completed"}','2026-08-08 00:04+00'),
 ('f5ae0000-0000-0000-0000-000000000005','f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001','f5a20000-0000-0000-0000-000000000001','canceled','{"status":"open"}','{"status":"canceled"}','2026-08-08 00:05+00'),
 ('f5ae0000-0000-0000-0000-000000000006','f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001','f5a20000-0000-0000-0000-000000000001','reassigned','{"assignee_membership_id":"f5a20000-0000-0000-0000-000000000001"}','{"assignee_membership_id":"f5a20000-0000-0000-0000-000000000006"}','2026-08-08 00:06+00'),
 ('f5ae0000-0000-0000-0000-000000000007','f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001','f5a20000-0000-0000-0000-000000000001','due_date_changed','{"due_at":null}','{"due_at":"2026-08-09T12:00:00+00:00"}','2026-08-08 00:07+00'),
 ('f5ae0000-0000-0000-0000-000000000008','f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001','f5a20000-0000-0000-0000-000000000001','priority_changed','{"priority":"normal"}','{"priority":"high"}','2026-08-08 00:08+00'),
 ('f5ae0000-0000-0000-0000-000000000009','f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001','f5a20000-0000-0000-0000-000000000001','details_updated','{"title":"Old","description":"Old secret"}','{"title":"New","description":"New secret"}','2026-08-08 00:09+00'),
 ('f5ae0000-0000-0000-0000-000000000010','f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001','f5a20000-0000-0000-0000-000000000001','relation_changed','{"related_entity_type":"payment_receipt","related_entity_id":"f5a60000-0000-0000-0000-000000000001"}','{"related_entity_type":"campaign","related_entity_id":"f5a40000-0000-0000-0000-000000000001"}','2026-08-08 00:10+00');

set local role authenticated;
reset "request.jwt.claim.sub";
select throws_ok($$select * from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001')$$,
  '28000','AUTH_REQUIRED','unauthenticated history is denied');
select pg_catalog.set_config('request.jwt.claim.sub','f5a00000-0000-0000-0000-000000000007',true);
select throws_ok($$select * from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001')$$,
  '42501','NOT_AUTHORIZED','Advertiser history is denied');
select pg_catalog.set_config('request.jwt.claim.sub','f5a00000-0000-0000-0000-000000000001',true);
select is((select pg_catalog.count(*) from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001')),10::bigint,'Owner sees complete visible Task history');
select pg_catalog.set_config('request.jwt.claim.sub','f5a00000-0000-0000-0000-000000000002',true);
select is((select pg_catalog.count(*) from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001')),10::bigint,'Administrator sees visible Task history');
select pg_catalog.set_config('request.jwt.claim.sub','f5a00000-0000-0000-0000-000000000003',true);
select is((select pg_catalog.count(*) from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001')),10::bigint,'Finance sees authorized Campaign Task history');
select pg_catalog.set_config('request.jwt.claim.sub','f5a00000-0000-0000-0000-000000000004',true);
select is((select pg_catalog.count(*) from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001')),10::bigint,'Sales Manager sees authorized Campaign Task history');
select throws_ok($$select * from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000002')$$,
  '22023','TASK_NOT_FOUND','invisible Task is indistinguishable from missing');
select pg_catalog.set_config('request.jwt.claim.sub','f5a00000-0000-0000-0000-000000000005',true);
select is((select pg_catalog.count(*) from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001')),10::bigint,'Designer sees authorized Campaign Task history');
select pg_catalog.set_config('request.jwt.claim.sub','f5a00000-0000-0000-0000-000000000006',true);
select is((select pg_catalog.count(*) from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001')),10::bigint,'assigned Salesperson sees current authorized Task history');
select pg_catalog.set_config('request.jwt.claim.sub','f5a00000-0000-0000-0000-000000000001',true);
select is((select summary_text from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001') where event_type='created'),'Task created.','created event is normalized');
select is((select summary_text from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001') where event_type='started'),'Task moved to In Progress.','started event is normalized');
select is((select summary_text from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001') where event_type='returned_to_open'),'Task returned to Open.','returned event is normalized');
select is((select summary_text from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001') where event_type='completed'),'Task completed.','completed event is normalized');
select is((select summary_text from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001') where event_type='canceled'),'Task canceled.','canceled event is normalized');
select results_eq($$select summary_text,previous_display_value,new_display_value from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001') where event_type='reassigned'$$,
  $$select 'Reassigned from Owner One to Sales Six.'::text,'Owner One'::text,'Sales Six'::text$$,'reassignment uses names, never Membership UUIDs');
select results_eq($$select previous_display_value,new_display_value from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001') where event_type='due_date_changed'$$,
  $$select 'Not set'::text,'2026-08-09 12:00 UTC'::text$$,'due date is normalized');
select results_eq($$select previous_display_value,new_display_value from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001') where event_type='priority_changed'$$,
  $$select 'Normal'::text,'High'::text$$,'priority is normalized');
select results_eq($$select summary_text,previous_display_value,new_display_value from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001') where event_type='details_updated'$$,
  $$select 'Task title and description updated.'::text,null::text,null::text$$,'details event omits historical descriptions');
select results_eq($$select previous_display_value,new_display_value from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001') where event_type='relation_changed'$$,
  $$select 'Payment receipt: Acme Market payment receipt'::text,'Campaign: Autumn Atlas'::text$$,'Owner receives safe authorized historical relation labels');
select pg_catalog.set_config('request.jwt.claim.sub','f5a00000-0000-0000-0000-000000000004',true);
select results_eq($$select summary_text,previous_display_value,new_display_value from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001') where event_type='relation_changed'$$,
  $$select 'Task relation changed.'::text,null::text,'Campaign: Autumn Atlas'::text$$,'hidden historical relation identity is suppressed');
select pg_catalog.set_config('request.jwt.claim.sub','f5a00000-0000-0000-0000-000000000001',true);
select is((select actor_display_name from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001') where event_type='created'),'Former Member','inactive historical actor retains safe name');
select results_eq($$select event_type from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001',2)$$,
  array['relation_changed','details_updated']::text[],'history is deterministic newest-first and limited');
select throws_ok($$select * from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001',0)$$,
  '22023','TASK_INVALID_INPUT','zero limit is rejected');
select throws_ok($$select * from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001',201)$$,
  '22023','TASK_INVALID_INPUT','limit over 200 is rejected');
select throws_ok($$select * from public.get_task_history('f5a10000-0000-0000-0000-000000000001',null)$$,
  '22023','TASK_INVALID_INPUT','null Task ID is rejected');
select ok(not exists(select 1 from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001') where summary_text ~* '[0-9a-f]{8}-[0-9a-f]{4}' or coalesce(previous_display_value,'') ~* '[0-9a-f]{8}-[0-9a-f]{4}' or coalesce(new_display_value,'') ~* '[0-9a-f]{8}-[0-9a-f]{4}'),'history values contain no UUIDs');
select ok(not exists(select 1 from public.get_task_history('f5a10000-0000-0000-0000-000000000001','f5a70000-0000-0000-0000-000000000001') where summary_text ~* '(operation|attention|previous_values|new_values)'),'history contains no raw operation, attention, or JSON fields');

select * from finish();
rollback;

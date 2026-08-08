begin;
create extension if not exists pgtap;
select plan(68);

-- Exact public contracts and execution boundary (1-31).
select has_function('public', 'get_tasks', array['uuid', 'text', 'integer'],
  'Task list RPC exists with one exact overload');
select is(
  pg_catalog.pg_get_function_arguments('public.get_tasks(uuid,text,integer)'::regprocedure),
  'p_org_id uuid, p_scope text DEFAULT ''active''::text, p_limit integer DEFAULT 100',
  'Task list inputs are trusted Organization plus bounded explicit scope');
select is(
  pg_catalog.pg_get_function_result('public.get_tasks(uuid,text,integer)'::regprocedure),
  'TABLE(task_id uuid, title text, description text, status text, priority text, due_at timestamp with time zone, is_overdue boolean, assignee_display_name text, has_assignee boolean, related_entity_type text, related_display_label text, origin text, created_at timestamp with time zone, updated_at timestamp with time zone, completed_at timestamp with time zone, canceled_at timestamp with time zone, can_start boolean, can_return_to_open boolean, can_complete boolean, can_cancel boolean, can_reassign boolean, can_edit_details boolean, can_change_due_at boolean, can_change_priority boolean, can_change_relation boolean)',
  'Task list returned schema is exact and minimal');
select is_definer('public', 'get_tasks', array['uuid', 'text', 'integer'],
  'Task list is SECURITY DEFINER');
select is((select pg_catalog.pg_get_userbyid(proowner) from pg_catalog.pg_proc
  where oid='public.get_tasks(uuid,text,integer)'::regprocedure), 'postgres',
  'Task list owner is postgres');
select is((select proconfig from pg_catalog.pg_proc
  where oid='public.get_tasks(uuid,text,integer)'::regprocedure),
  array['search_path=""']::text[], 'Task list search path is empty');
select is((select provolatile from pg_catalog.pg_proc
  where oid='public.get_tasks(uuid,text,integer)'::regprocedure), 's'::"char",
  'Task list is STABLE');
select is((select pg_catalog.count(*) from pg_catalog.pg_proc p
  join pg_catalog.pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public' and p.proname='get_tasks'), 1::bigint,
  'Task list has one overload');
select ok(not has_function_privilege('public',
  'public.get_tasks(uuid,text,integer)', 'execute'), 'PUBLIC cannot execute Task list');
select function_privs_are('public','get_tasks',array['uuid','text','integer'],
  'anon',array[]::text[],'anon cannot execute Task list');
select function_privs_are('public','get_tasks',array['uuid','text','integer'],
  'authenticated',array['EXECUTE'],'authenticated can execute Task list');
select function_privs_are('public','get_tasks',array['uuid','text','integer'],
  'service_role',array[]::text[],'service role cannot execute Task list');
select ok((select prosrc !~* '\m(insert|update|delete|merge|truncate)\M'
  from pg_catalog.pg_proc where oid='public.get_tasks(uuid,text,integer)'::regprocedure),
  'Task list contains no mutation');
select ok((select prosrc !~* '\mexecute\M' from pg_catalog.pg_proc
  where oid='public.get_tasks(uuid,text,integer)'::regprocedure),
  'Task list contains no dynamic SQL');
select ok(pg_catalog.pg_get_function_result(
  'public.get_tasks(uuid,text,integer)'::regprocedure)
  !~* '(organization_id|created_by|membership_id|related_entity_id|source_attention|operation|event_id)',
  'Task list excludes internal tenant, Membership, relation, attention, operation, and event IDs');
select is((select (pg_catalog.length(prosrc)-pg_catalog.length(
  pg_catalog.replace(prosrc,'statement_timestamp','')))/pg_catalog.length('statement_timestamp')
  from pg_catalog.pg_proc where oid='public.get_tasks(uuid,text,integer)'::regprocedure),
  1, 'Task list captures one statement-stable instant');

select has_function('public','get_task_assignable_members_for_creation',array['uuid'],
  'creation assignment projection exists');
select is(pg_catalog.pg_get_function_result(
  'public.get_task_assignable_members_for_creation(uuid)'::regprocedure),
  'TABLE(membership_id uuid, display_name text, role organization_role)',
  'creation assignment schema is minimal');
select is_definer('public','get_task_assignable_members_for_creation',array['uuid'],
  'creation assignment projection is SECURITY DEFINER');
select is((select provolatile from pg_catalog.pg_proc where oid=
  'public.get_task_assignable_members_for_creation(uuid)'::regprocedure), 's'::"char",
  'creation assignment projection is STABLE');
select function_privs_are('public','get_task_assignable_members_for_creation',array['uuid'],
  'authenticated',array['EXECUTE'],'authenticated can execute creation assignment projection');

select has_function('public','get_task_assignable_members',array['uuid','uuid'],
  'existing-Task assignment projection exists');
select is(pg_catalog.pg_get_function_arguments(
  'public.get_task_assignable_members(uuid,uuid)'::regprocedure),
  'p_org_id uuid, p_task_id uuid', 'existing-Task assignment inputs are exact');
select is(pg_catalog.pg_get_function_result(
  'public.get_task_assignable_members(uuid,uuid)'::regprocedure),
  'TABLE(membership_id uuid, display_name text, role organization_role)',
  'existing-Task assignment schema is minimal');
select is_definer('public','get_task_assignable_members',array['uuid','uuid'],
  'existing-Task assignment projection is SECURITY DEFINER');
select is((select provolatile from pg_catalog.pg_proc where oid=
  'public.get_task_assignable_members(uuid,uuid)'::regprocedure), 's'::"char",
  'existing-Task assignment projection is STABLE');
select function_privs_are('public','get_task_assignable_members',array['uuid','uuid'],
  'authenticated',array['EXECUTE'],'authenticated can execute existing-Task assignment projection');
select function_privs_are('public','resolve_task_reader_context',array['uuid'],
  'authenticated',array[]::text[],'reader context helper is internal');
select function_privs_are('public','task_read_relation_permitted',
  array['uuid','uuid','organization_role','text','uuid'],
  'authenticated',array[]::text[],'relation visibility helper is internal');
select function_privs_are('public','task_read_related_label',array['uuid','text','uuid'],
  'authenticated',array[]::text[],'related label helper is internal');
select policies_are('storage','objects',array['artwork_asset_intakes_exact_insert'],
  'Storage policy inventory is unchanged');

-- Tenant, actor, relation, and Task fixtures.
insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
select ('f3c00000-0000-0000-0000-'||pg_catalog.lpad(n::text,12,'0'))::uuid,
  'f3c-'||n||'@example.com','x','{}',pg_catalog.now(),pg_catalog.now()
from pg_catalog.generate_series(1,10) as n;

insert into public.organizations(id,name,status) values
  ('f3c10000-0000-0000-0000-000000000001','F3C Primary','active'),
  ('f3c10000-0000-0000-0000-000000000002','F3C Foreign','active');

insert into public.profiles(id,display_name,normalized_email,active_organization_id,status)
select ('f3c00000-0000-0000-0000-'||pg_catalog.lpad(n::text,12,'0'))::uuid,
  case n when 1 then 'Owner One' when 2 then 'Admin Two' when 3 then 'Finance Three'
    when 4 then 'Manager Four' when 5 then 'Designer Five' when 6 then 'Sales Six'
    when 7 then 'Sales Seven' when 8 then 'Advertiser Eight' when 9 then 'Inactive Nine'
    else 'Foreign Ten' end,
  'f3c-'||n||'@example.com',
  case when n=10 then 'f3c10000-0000-0000-0000-000000000002'::uuid
    else 'f3c10000-0000-0000-0000-000000000001'::uuid end,
  'active'::public.record_status
from pg_catalog.generate_series(1,10) as n;

insert into public.organization_memberships(id,organization_id,user_id,role,status) values
 ('f3c20000-0000-0000-0000-000000000001','f3c10000-0000-0000-0000-000000000001','f3c00000-0000-0000-0000-000000000001','owner','active'),
 ('f3c20000-0000-0000-0000-000000000002','f3c10000-0000-0000-0000-000000000001','f3c00000-0000-0000-0000-000000000002','administrator','active'),
 ('f3c20000-0000-0000-0000-000000000003','f3c10000-0000-0000-0000-000000000001','f3c00000-0000-0000-0000-000000000003','finance','active'),
 ('f3c20000-0000-0000-0000-000000000004','f3c10000-0000-0000-0000-000000000001','f3c00000-0000-0000-0000-000000000004','sales_manager','active'),
 ('f3c20000-0000-0000-0000-000000000005','f3c10000-0000-0000-0000-000000000001','f3c00000-0000-0000-0000-000000000005','designer','active'),
 ('f3c20000-0000-0000-0000-000000000006','f3c10000-0000-0000-0000-000000000001','f3c00000-0000-0000-0000-000000000006','salesperson','active'),
 ('f3c20000-0000-0000-0000-000000000007','f3c10000-0000-0000-0000-000000000001','f3c00000-0000-0000-0000-000000000007','salesperson','active'),
 ('f3c20000-0000-0000-0000-000000000008','f3c10000-0000-0000-0000-000000000001','f3c00000-0000-0000-0000-000000000008','advertiser','active'),
 ('f3c20000-0000-0000-0000-000000000009','f3c10000-0000-0000-0000-000000000001','f3c00000-0000-0000-0000-000000000009','salesperson','archived'),
 ('f3c20000-0000-0000-0000-000000000010','f3c10000-0000-0000-0000-000000000002','f3c00000-0000-0000-0000-000000000010','owner','active');

insert into public.advertisers(id,organization_id,name,normalized_name,category,status) values
 ('f3c30000-0000-0000-0000-000000000001','f3c10000-0000-0000-0000-000000000001','Acme Market','acme market','Retail','active');
insert into public.campaigns(id,organization_id,name,territory,product_type,currency,
 publication_date,sales_deadline,artwork_deadline,proof_deadline,print_deadline,
 mailing_quantity,estimated_printing_cost_cents,estimated_postage_cost_cents,
 configured_slot_count,standard_slot_price_cents,category_exclusivity_enabled,status) values
 ('f3c40000-0000-0000-0000-000000000001','f3c10000-0000-0000-0000-000000000001',
  'Autumn Atlas','North','Postcard','USD','2090-06-01','2090-01-01','2090-02-01','2090-03-01','2090-04-01',
  1000,10000,20000,1,1000,false,'selling');
insert into public.opportunities(id,organization_id,advertiser_id,campaign_id,assigned_membership_id,stage) values
 ('f3c50000-0000-0000-0000-000000000001','f3c10000-0000-0000-0000-000000000001',
  'f3c30000-0000-0000-0000-000000000001','f3c40000-0000-0000-0000-000000000001',
  'f3c20000-0000-0000-0000-000000000006','contacted');
insert into public.payment_receipts(id,organization_id,advertiser_id,gross_amount_cents,currency,
 received_at,payment_method,recorded_by_membership_id) values
 ('f3c60000-0000-0000-0000-000000000001','f3c10000-0000-0000-0000-000000000001',
  'f3c30000-0000-0000-0000-000000000001',1000,'USD',pg_catalog.now(),'ach',
  'f3c20000-0000-0000-0000-000000000003');

insert into public.tasks(id,organization_id,title,status,priority,assignee_membership_id,
 created_by_membership_id,due_at,completed_at,canceled_at,related_entity_type,related_entity_id,
 origin,created_at,updated_at) values
 ('f3c70000-0000-0000-0000-000000000001','f3c10000-0000-0000-0000-000000000001','Owner relationless','open','normal',null,'f3c20000-0000-0000-0000-000000000001','2020-01-01',null,null,null,null,'manual','2020-01-01','2020-01-01'),
 ('f3c70000-0000-0000-0000-000000000002','f3c10000-0000-0000-0000-000000000001','Manager relationless','open','normal','f3c20000-0000-0000-0000-000000000004','f3c20000-0000-0000-0000-000000000004',null,null,null,null,null,'manual','2020-01-02','2020-01-02'),
 ('f3c70000-0000-0000-0000-000000000003','f3c10000-0000-0000-0000-000000000001','Urgent Sales Six','open','urgent','f3c20000-0000-0000-0000-000000000006','f3c20000-0000-0000-0000-000000000001','2090-01-01',null,null,'campaign','f3c40000-0000-0000-0000-000000000001','manual','2020-01-03','2020-01-03'),
 ('f3c70000-0000-0000-0000-000000000004','f3c10000-0000-0000-0000-000000000001','High Sales Seven','open','high','f3c20000-0000-0000-0000-000000000007','f3c20000-0000-0000-0000-000000000001','2020-01-01',null,null,'campaign','f3c40000-0000-0000-0000-000000000001','manual','2020-01-04','2020-01-04'),
 ('f3c70000-0000-0000-0000-000000000005','f3c10000-0000-0000-0000-000000000001','Finance Receipt','open','normal','f3c20000-0000-0000-0000-000000000003','f3c20000-0000-0000-0000-000000000003',null,null,null,'payment_receipt','f3c60000-0000-0000-0000-000000000001','manual','2020-01-05','2020-01-05'),
 ('f3c70000-0000-0000-0000-000000000006','f3c10000-0000-0000-0000-000000000001','Missing Production Evidence','open','normal','f3c20000-0000-0000-0000-000000000004','f3c20000-0000-0000-0000-000000000001',null,null,null,'production_package','f3c80000-0000-0000-0000-000000000001','manual','2020-01-06','2020-01-06'),
 ('f3c70000-0000-0000-0000-000000000007','f3c10000-0000-0000-0000-000000000001','Inactive Assignment','open','normal','f3c20000-0000-0000-0000-000000000009','f3c20000-0000-0000-0000-000000000001',null,null,null,null,null,'manual','2020-01-07','2020-01-07'),
 ('f3c70000-0000-0000-0000-000000000008','f3c10000-0000-0000-0000-000000000001','Completed Recent','completed','normal',null,'f3c20000-0000-0000-0000-000000000001','2020-01-01','2025-01-02',null,null,null,'manual','2020-01-08','2025-01-02'),
 ('f3c70000-0000-0000-0000-000000000009','f3c10000-0000-0000-0000-000000000001','Completed Old','completed','normal',null,'f3c20000-0000-0000-0000-000000000001',null,'2025-01-01',null,null,null,'manual','2020-01-09','2025-01-01'),
 ('f3c70000-0000-0000-0000-000000000010','f3c10000-0000-0000-0000-000000000001','Canceled Recent','canceled','normal',null,'f3c20000-0000-0000-0000-000000000001',null,null,'2025-01-02',null,null,'manual','2020-01-10','2025-01-02'),
 ('f3c70000-0000-0000-0000-000000000011','f3c10000-0000-0000-0000-000000000001','Canceled Old','canceled','normal',null,'f3c20000-0000-0000-0000-000000000001',null,null,'2025-01-01',null,null,'manual','2020-01-11','2025-01-01'),
 ('f3c70000-0000-0000-0000-000000000012','f3c10000-0000-0000-0000-000000000002','Foreign Task','open','urgent',null,'f3c20000-0000-0000-0000-000000000010',null,null,null,null,null,'manual','2020-01-12','2020-01-12');

set local role authenticated;
reset "request.jwt.claim.sub";
-- Authentication, inputs, and tenancy (32-38).
select throws_ok($$select * from public.get_tasks('f3c10000-0000-0000-0000-000000000001')$$,
  '28000',null,'unauthenticated Task read is denied');
select pg_catalog.set_config('request.jwt.claim.sub','f3c00000-0000-0000-0000-000000000008',true);
select throws_ok($$select * from public.get_tasks('f3c10000-0000-0000-0000-000000000001')$$,
  '42501',null,'Advertiser Task read is denied');
select pg_catalog.set_config('request.jwt.claim.sub','f3c00000-0000-0000-0000-000000000001',true);
select throws_ok($$select * from public.get_tasks('f3c10000-0000-0000-0000-000000000001','mine')$$,
  '22023',null,'unknown Task scope is rejected');
select throws_ok($$select * from public.get_tasks('f3c10000-0000-0000-0000-000000000001','active',0)$$,
  '22023',null,'zero limit is rejected');
select throws_ok($$select * from public.get_tasks('f3c10000-0000-0000-0000-000000000001','active',201)$$,
  '22023',null,'limit above 200 is rejected');
select throws_ok($$select * from public.get_tasks('f3c10000-0000-0000-0000-000000000002')$$,
  '42501',null,'foreign Organization input is denied');
select is((select pg_catalog.count(*) from public.get_tasks(
  'f3c10000-0000-0000-0000-000000000001','all')),11::bigint,
  'Owner sees all and only Primary Organization Tasks');

-- Role projections and relation coarsening (39-48).
select pg_catalog.set_config('request.jwt.claim.sub','f3c00000-0000-0000-0000-000000000002',true);
select is((select pg_catalog.count(*) from public.get_tasks(
  'f3c10000-0000-0000-0000-000000000001','all')),11::bigint,
  'Administrator sees every Organization Task');
select pg_catalog.set_config('request.jwt.claim.sub','f3c00000-0000-0000-0000-000000000003',true);
select results_eq($$select title from public.get_tasks('f3c10000-0000-0000-0000-000000000001')$$,
  array['Urgent Sales Six','High Sales Seven','Finance Receipt']::text[],
  'Finance sees accepted Campaign and precise payment-receipt Tasks only');
select pg_catalog.set_config('request.jwt.claim.sub','f3c00000-0000-0000-0000-000000000004',true);
select results_eq($$select title from public.get_tasks('f3c10000-0000-0000-0000-000000000001')$$,
  array['Urgent Sales Six','High Sales Seven','Manager relationless']::text[],
  'Sales Manager sees sales coordination and own relationless Tasks');
select pg_catalog.set_config('request.jwt.claim.sub','f3c00000-0000-0000-0000-000000000005',true);
select results_eq($$select title from public.get_tasks('f3c10000-0000-0000-0000-000000000001')$$,
  array['Urgent Sales Six','High Sales Seven']::text[],
  'Designer sees authorized Campaign Tasks without Finance detail');
select pg_catalog.set_config('request.jwt.claim.sub','f3c00000-0000-0000-0000-000000000006',true);
select results_eq($$select title from public.get_tasks('f3c10000-0000-0000-0000-000000000001')$$,
  array['Urgent Sales Six']::text[],
  'Salesperson sees only their Task lineage with current entity authority');
select pg_catalog.set_config('request.jwt.claim.sub','f3c00000-0000-0000-0000-000000000007',true);
select results_eq($$select title from public.get_tasks('f3c10000-0000-0000-0000-000000000001')$$,
  array[]::text[],
  'another Salesperson cannot infer a Task for an entity assigned to their peer');
select pg_catalog.set_config('request.jwt.claim.sub','f3c00000-0000-0000-0000-000000000001',true);
select results_eq($$select related_entity_type,related_display_label from public.get_tasks(
 'f3c10000-0000-0000-0000-000000000001') where title='Missing Production Evidence'$$,
 $$select null::text,null::text$$,'missing related evidence is coarsened for visible Owner Task');
select pg_catalog.set_config('request.jwt.claim.sub','f3c00000-0000-0000-0000-000000000004',true);
select is((select pg_catalog.count(*) from public.get_tasks(
 'f3c10000-0000-0000-0000-000000000001') where title='Missing Production Evidence'),0::bigint,
 'hidden relation does not become a Manager side channel through assignment');
select pg_catalog.set_config('request.jwt.claim.sub','f3c00000-0000-0000-0000-000000000001',true);
select is((select assignee_display_name from public.get_tasks(
 'f3c10000-0000-0000-0000-000000000001') where title='Inactive Assignment'),
 'Inactive Nine (inactive)','inactive historical assignee is safely labeled');
select results_eq($$select related_entity_type,related_display_label from public.get_tasks(
 'f3c10000-0000-0000-0000-000000000001') where title='Finance Receipt'$$,
 $$select 'payment_receipt'::text,'Acme Market payment receipt'::text$$,
 'authorized payment receipt label is human-readable and contains no evidence ID');

-- Ordering, limit, and derived state (49-56).
select results_eq($$select title from public.get_tasks(
 'f3c10000-0000-0000-0000-000000000001','active')$$,
 array['Urgent Sales Six','High Sales Seven','Owner relationless','Manager relationless',
 'Finance Receipt','Missing Production Evidence','Inactive Assignment']::text[],
 'active ordering is priority, overdue, due time, creation time, and Task ID');
select results_eq($$select title from public.get_tasks(
 'f3c10000-0000-0000-0000-000000000001','completed')$$,
 array['Completed Recent','Completed Old']::text[],'completed ordering is deterministic recent-first');
select results_eq($$select title from public.get_tasks(
 'f3c10000-0000-0000-0000-000000000001','canceled')$$,
 array['Canceled Recent','Canceled Old']::text[],'canceled ordering is deterministic recent-first');
select is((select title from public.get_tasks(
 'f3c10000-0000-0000-0000-000000000001','all') limit 1),
 'Urgent Sales Six','all scope places active queue before terminal history');
select is((select pg_catalog.count(*) from public.get_tasks(
 'f3c10000-0000-0000-0000-000000000001','active',2)),2::bigint,
 'limit is applied after authorization and ordering');
select is((select is_overdue from public.get_tasks(
 'f3c10000-0000-0000-0000-000000000001') where title='Owner relationless'),true,
 'active overdue state is derived at read time');
select is((select is_overdue from public.get_tasks(
 'f3c10000-0000-0000-0000-000000000001','completed') where title='Completed Recent'),false,
 'terminal Task is never overdue');
select ok(not exists(select 1 from public.get_tasks(
 'f3c10000-0000-0000-0000-000000000001','all')
 where related_display_label ~* '[0-9a-f]{8}-[0-9a-f]{4}'),
 'related labels never fall back to UUIDs');

-- Role-specific assignment option disclosure (57-68).
select results_eq($$select role::text from public.get_task_assignable_members_for_creation(
 'f3c10000-0000-0000-0000-000000000001') order by role::text$$,
 array['administrator','designer','finance','owner','sales_manager','salesperson','salesperson']::text[],
 'Owner receives every active internal eligible role, no Advertiser or inactive Membership');
select pg_catalog.set_config('request.jwt.claim.sub','f3c00000-0000-0000-0000-000000000004',true);
select results_eq($$select role::text from public.get_task_assignable_members_for_creation(
 'f3c10000-0000-0000-0000-000000000001') order by role::text$$,
 array['administrator','designer','owner','sales_manager','salesperson','salesperson']::text[],
 'Sales Manager assignment options follow F3B matrix');
select pg_catalog.set_config('request.jwt.claim.sub','f3c00000-0000-0000-0000-000000000003',true);
select results_eq($$select role::text from public.get_task_assignable_members_for_creation(
 'f3c10000-0000-0000-0000-000000000001') order by role::text$$,
 array['administrator','finance','owner']::text[],'Finance assignment options follow F3B matrix');
select pg_catalog.set_config('request.jwt.claim.sub','f3c00000-0000-0000-0000-000000000005',true);
select results_eq($$select role::text from public.get_task_assignable_members_for_creation(
 'f3c10000-0000-0000-0000-000000000001') order by role::text$$,
 array['administrator','designer','owner']::text[],'Designer assignment options follow F3B matrix');
select pg_catalog.set_config('request.jwt.claim.sub','f3c00000-0000-0000-0000-000000000006',true);
select results_eq($$select membership_id from public.get_task_assignable_members_for_creation(
 'f3c10000-0000-0000-0000-000000000001')$$,
 array['f3c20000-0000-0000-0000-000000000006'::uuid],
 'Salesperson receives only their own Membership option');
select results_eq($$select membership_id from public.get_task_assignable_members(
 'f3c10000-0000-0000-0000-000000000001','f3c70000-0000-0000-0000-000000000003')$$,
 array['f3c20000-0000-0000-0000-000000000006'::uuid],
 'existing visible Task uses the same role-safe assignment matrix');
select throws_ok($$select * from public.get_task_assignable_members(
 'f3c10000-0000-0000-0000-000000000001','f3c70000-0000-0000-0000-000000000004')$$,
 '22023','TASK_NOT_FOUND','hidden peer Task is indistinguishable from missing');
select pg_catalog.set_config('request.jwt.claim.sub','f3c00000-0000-0000-0000-000000000001',true);
select is((select pg_catalog.count(*) from public.get_task_assignable_members(
 'f3c10000-0000-0000-0000-000000000001','f3c70000-0000-0000-0000-000000000008')),
 0::bigint,'terminal Task has no assignment options');
select throws_ok($$select * from public.get_task_assignable_members(
 'f3c10000-0000-0000-0000-000000000001','f3c70000-0000-0000-0000-000000000012')$$,
 '22023','TASK_NOT_FOUND','foreign Task is indistinguishable from missing');
select throws_ok($$select * from public.get_task_assignable_members(
 'f3c10000-0000-0000-0000-000000000001',null)$$,
 '22023','TASK_INVALID_INPUT','null existing Task input is rejected');
select ok(pg_catalog.pg_get_function_result(
 'public.get_task_assignable_members(uuid,uuid)'::regprocedure)
 !~* '(email|profile|user_id|status)','assignment schema exposes no email, Profile, user, or status field');
select ok(not exists(select 1 from public.get_task_assignable_members_for_creation(
 'f3c10000-0000-0000-0000-000000000001') where display_name ~ '@'),
 'assignment display values contain no email addresses');

select * from finish();
rollback;

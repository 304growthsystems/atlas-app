begin;
create extension if not exists pgtap;
select plan(78);

-- Exact public contract and execution boundary (1-18).
select has_function('public','get_task_operational_follow_up',array['uuid','integer'],
  'Task operational follow-up RPC exists with one exact overload');
select is(pg_catalog.pg_get_function_arguments(
  'public.get_task_operational_follow_up(uuid,integer)'::regprocedure),
  'p_org_id uuid, p_limit integer DEFAULT 100',
  'follow-up inputs are trusted Organization plus bounded limit');
select is(pg_catalog.pg_get_function_result(
  'public.get_task_operational_follow_up(uuid,integer)'::regprocedure),
  'TABLE(task_id uuid, title text, status text, priority text, due_at timestamp with time zone, is_overdue boolean, assignee_inactive boolean, assignee_display_name text, related_entity_type text, related_display_label text, origin text, created_at timestamp with time zone, can_reassign boolean, can_complete boolean)',
  'follow-up returned schema is exact and minimal');
select is((select pg_catalog.pg_get_userbyid(proowner) from pg_catalog.pg_proc where oid=
  'public.get_task_operational_follow_up(uuid,integer)'::regprocedure),'postgres',
  'follow-up owner is postgres');
select is_definer('public','get_task_operational_follow_up',array['uuid','integer'],
  'follow-up RPC is SECURITY DEFINER');
select is((select provolatile from pg_catalog.pg_proc where oid=
  'public.get_task_operational_follow_up(uuid,integer)'::regprocedure),'s'::"char",
  'follow-up RPC is STABLE');
select is((select proconfig from pg_catalog.pg_proc where oid=
  'public.get_task_operational_follow_up(uuid,integer)'::regprocedure),
  array['search_path=""']::text[],'follow-up RPC search path is empty');
select is((select pg_catalog.count(*) from pg_catalog.pg_proc p
  join pg_catalog.pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public' and p.proname='get_task_operational_follow_up'),1::bigint,
  'follow-up RPC has one overload');
select ok(not has_function_privilege('public',
  'public.get_task_operational_follow_up(uuid,integer)','execute'),
  'PUBLIC cannot execute follow-up RPC');
select function_privs_are('public','get_task_operational_follow_up',array['uuid','integer'],
  'anon',array[]::text[],'anon cannot execute follow-up RPC');
select function_privs_are('public','get_task_operational_follow_up',array['uuid','integer'],
  'authenticated',array['EXECUTE'],'authenticated alone can execute follow-up RPC');
select function_privs_are('public','get_task_operational_follow_up',array['uuid','integer'],
  'service_role',array[]::text[],'service role cannot execute follow-up RPC');
select ok((select prosrc !~* '\m(insert|update|delete|merge|truncate)\M'
  from pg_catalog.pg_proc where oid=
  'public.get_task_operational_follow_up(uuid,integer)'::regprocedure),
  'follow-up RPC contains no mutation');
select ok((select prosrc !~* '\mexecute\M' from pg_catalog.pg_proc where oid=
  'public.get_task_operational_follow_up(uuid,integer)'::regprocedure),
  'follow-up RPC contains no dynamic SQL');
select ok(pg_catalog.pg_get_function_result(
  'public.get_task_operational_follow_up(uuid,integer)'::regprocedure)
  !~* '(organization_id|created_by|membership_id|related_entity_id|source_attention|operation_id|event_id|receipt_id)',
  'follow-up schema excludes tenant, Membership, relation, attention, operation, event, and evidence IDs');
select is((select (pg_catalog.length(prosrc)-pg_catalog.length(pg_catalog.replace(
  prosrc,'statement_timestamp','')))/pg_catalog.length('statement_timestamp')
  from pg_catalog.pg_proc where oid=
  'public.get_task_operational_follow_up(uuid,integer)'::regprocedure),1,
  'follow-up RPC captures one statement-stable instant');
select ok(pg_catalog.pg_get_function_result(
  'public.get_task_operational_follow_up(uuid,integer)'::regprocedure)
  !~* '(attention_key|source_attention_key)',
  'follow-up contract exposes no attention or source-attention key');
select policies_are('storage','objects',array['artwork_asset_intakes_exact_insert'],
  'Storage policy inventory is unchanged');

-- Tenant, actor, relation, production, and Task fixtures.
insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
select ('f6a00000-0000-0000-0000-'||pg_catalog.lpad(n::text,12,'0'))::uuid,
  'f6a-'||n||'@example.com','x','{}',pg_catalog.now(),pg_catalog.now()
from pg_catalog.generate_series(1,14) as n;

insert into public.organizations(id,name,status) values
 ('f6a10000-0000-0000-0000-000000000001','F6A Primary','active'),
 ('f6a10000-0000-0000-0000-000000000002','F6A Foreign','active');

insert into public.profiles(id,display_name,normalized_email,active_organization_id,status)
select ('f6a00000-0000-0000-0000-'||pg_catalog.lpad(n::text,12,'0'))::uuid,
  case n when 1 then 'Owner One' when 2 then 'Admin Two'
    when 3 then 'Finance Three' when 4 then 'Manager Four'
    when 5 then 'Designer Five' when 6 then 'Sales Six'
    when 7 then 'Sales Seven' when 8 then 'Advertiser Eight'
    when 9 then 'Inactive Profile' when 10 then 'Inactive Membership'
    when 11 then 'Wrong Selection' when 12 then 'Foreign Owner'
    when 13 then 'Former Member' else null end,
  'f6a-'||n||'@example.com',
  case when n in (11,12) then 'f6a10000-0000-0000-0000-000000000002'::uuid
    else 'f6a10000-0000-0000-0000-000000000001'::uuid end,
  case when n=9 then 'archived' else 'active' end::public.record_status
from pg_catalog.generate_series(1,14) as n;

insert into public.organization_memberships(id,organization_id,user_id,role,status) values
 ('f6a20000-0000-0000-0000-000000000001','f6a10000-0000-0000-0000-000000000001','f6a00000-0000-0000-0000-000000000001','owner','active'),
 ('f6a20000-0000-0000-0000-000000000002','f6a10000-0000-0000-0000-000000000001','f6a00000-0000-0000-0000-000000000002','administrator','active'),
 ('f6a20000-0000-0000-0000-000000000003','f6a10000-0000-0000-0000-000000000001','f6a00000-0000-0000-0000-000000000003','finance','active'),
 ('f6a20000-0000-0000-0000-000000000004','f6a10000-0000-0000-0000-000000000001','f6a00000-0000-0000-0000-000000000004','sales_manager','active'),
 ('f6a20000-0000-0000-0000-000000000005','f6a10000-0000-0000-0000-000000000001','f6a00000-0000-0000-0000-000000000005','designer','active'),
 ('f6a20000-0000-0000-0000-000000000006','f6a10000-0000-0000-0000-000000000001','f6a00000-0000-0000-0000-000000000006','salesperson','active'),
 ('f6a20000-0000-0000-0000-000000000007','f6a10000-0000-0000-0000-000000000001','f6a00000-0000-0000-0000-000000000007','salesperson','active'),
 ('f6a20000-0000-0000-0000-000000000008','f6a10000-0000-0000-0000-000000000001','f6a00000-0000-0000-0000-000000000008','advertiser','active'),
 ('f6a20000-0000-0000-0000-000000000009','f6a10000-0000-0000-0000-000000000001','f6a00000-0000-0000-0000-000000000009','salesperson','active'),
 ('f6a20000-0000-0000-0000-000000000010','f6a10000-0000-0000-0000-000000000001','f6a00000-0000-0000-0000-000000000010','salesperson','archived'),
 ('f6a20000-0000-0000-0000-000000000011','f6a10000-0000-0000-0000-000000000001','f6a00000-0000-0000-0000-000000000011','salesperson','active'),
 ('f6a20000-0000-0000-0000-000000000012','f6a10000-0000-0000-0000-000000000002','f6a00000-0000-0000-0000-000000000012','owner','active'),
 ('f6a20000-0000-0000-0000-000000000013','f6a10000-0000-0000-0000-000000000001','f6a00000-0000-0000-0000-000000000013','salesperson','archived'),
 ('f6a20000-0000-0000-0000-000000000014','f6a10000-0000-0000-0000-000000000001','f6a00000-0000-0000-0000-000000000014','designer','archived');

insert into public.advertisers(id,organization_id,name,normalized_name,category,status) values
 ('f6a30000-0000-0000-0000-000000000001','f6a10000-0000-0000-0000-000000000001','Acme Market','acme market','Retail','active'),
 ('f6a30000-0000-0000-0000-000000000002','f6a10000-0000-0000-0000-000000000001','Bravo Shop','bravo shop','Services','active');
insert into public.campaigns(id,organization_id,name,territory,product_type,currency,
 publication_date,sales_deadline,artwork_deadline,proof_deadline,print_deadline,
 mailing_quantity,estimated_printing_cost_cents,estimated_postage_cost_cents,
 configured_slot_count,standard_slot_price_cents,category_exclusivity_enabled,status) values
 ('f6a40000-0000-0000-0000-000000000001','f6a10000-0000-0000-0000-000000000001','Autumn Atlas','North','Postcard','USD','2090-06-01','2090-01-01','2090-02-01','2090-03-01','2090-04-01',1000,100,100,1,100,false,'selling'),
 ('f6a40000-0000-0000-0000-000000000002','f6a10000-0000-0000-0000-000000000001','Winter Atlas','South','Postcard','USD','2091-06-01','2091-01-01','2091-02-01','2091-03-01','2091-04-01',1000,100,100,1,100,false,'selling');
insert into public.opportunities(id,organization_id,advertiser_id,campaign_id,assigned_membership_id,stage) values
 ('f6a50000-0000-0000-0000-000000000001','f6a10000-0000-0000-0000-000000000001','f6a30000-0000-0000-0000-000000000001','f6a40000-0000-0000-0000-000000000001','f6a20000-0000-0000-0000-000000000006','contacted'),
 ('f6a50000-0000-0000-0000-000000000002','f6a10000-0000-0000-0000-000000000001','f6a30000-0000-0000-0000-000000000002','f6a40000-0000-0000-0000-000000000002','f6a20000-0000-0000-0000-000000000007','contacted');
insert into public.payment_receipts(id,organization_id,advertiser_id,gross_amount_cents,currency,
 received_at,payment_method,recorded_by_membership_id) values
 ('f6a60000-0000-0000-0000-000000000001','f6a10000-0000-0000-0000-000000000001','f6a30000-0000-0000-0000-000000000001',1000,'USD','2026-08-08','ach','f6a20000-0000-0000-0000-000000000003');
insert into public.campaign_production_releases(id,organization_id,campaign_id,operation_id,
 source_status,target_status,releasing_membership_id) values
 ('f6a61000-0000-0000-0000-000000000001','f6a10000-0000-0000-0000-000000000001','f6a40000-0000-0000-0000-000000000001','f6a62000-0000-0000-0000-000000000001','proofing','ready_for_print','f6a20000-0000-0000-0000-000000000001');
insert into public.campaign_production_packages(id,organization_id,campaign_id,
 campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,
 manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,
 creating_membership_id) values
 ('f6a63000-0000-0000-0000-000000000001','f6a10000-0000-0000-0000-000000000001','f6a40000-0000-0000-0000-000000000001','f6a61000-0000-0000-0000-000000000001','f6a64000-0000-0000-0000-000000000001',1,'atlas.production-manifest.v1','{}',repeat('a',64),repeat('b',64),1,1,'f6a20000-0000-0000-0000-000000000001');

insert into public.tasks(id,organization_id,title,status,priority,assignee_membership_id,
 created_by_membership_id,due_at,completed_at,canceled_at,related_entity_type,related_entity_id,
 origin,source_attention_key,created_at,updated_at) values
 ('f6a70000-0000-0000-0000-000000000001','f6a10000-0000-0000-0000-000000000001','Open overdue','open','normal',null,'f6a20000-0000-0000-0000-000000000001','2018-01-01',null,null,null,null,'manual',null,'2020-01-01','2020-01-01'),
 ('f6a70000-0000-0000-0000-000000000002','f6a10000-0000-0000-0000-000000000001','In progress overdue','in_progress','normal','f6a20000-0000-0000-0000-000000000006','f6a20000-0000-0000-0000-000000000001','2019-01-01',null,null,'campaign','f6a40000-0000-0000-0000-000000000001','manual',null,'2020-01-02','2020-01-02'),
 ('f6a70000-0000-0000-0000-000000000003','f6a10000-0000-0000-0000-000000000001','Urgent undated','open','urgent','f6a20000-0000-0000-0000-000000000006','f6a20000-0000-0000-0000-000000000001',null,null,null,'campaign','f6a40000-0000-0000-0000-000000000001','from_attention','oa1_'||repeat('a',64),'2020-01-03','2020-01-03'),
 ('f6a70000-0000-0000-0000-000000000004','f6a10000-0000-0000-0000-000000000001','Inactive normal undated','open','normal','f6a20000-0000-0000-0000-000000000013','f6a20000-0000-0000-0000-000000000001',null,null,null,null,null,'manual',null,'2020-01-04','2020-01-04'),
 ('f6a70000-0000-0000-0000-000000000005','f6a10000-0000-0000-0000-000000000001','High future excluded','open','high',null,'f6a20000-0000-0000-0000-000000000001','2090-01-01',null,null,'campaign','f6a40000-0000-0000-0000-000000000001','manual',null,'2020-01-05','2020-01-05'),
 ('f6a70000-0000-0000-0000-000000000006','f6a10000-0000-0000-0000-000000000001','Normal future excluded','open','normal',null,'f6a20000-0000-0000-0000-000000000001','2090-01-01',null,null,'campaign','f6a40000-0000-0000-0000-000000000001','manual',null,'2020-01-06','2020-01-06'),
 ('f6a70000-0000-0000-0000-000000000007','f6a10000-0000-0000-0000-000000000001','Unassigned undated excluded','open','normal',null,'f6a20000-0000-0000-0000-000000000001',null,null,null,null,null,'manual',null,'2020-01-07','2020-01-07'),
 ('f6a70000-0000-0000-0000-000000000008','f6a10000-0000-0000-0000-000000000001','Completed overdue excluded','completed','urgent',null,'f6a20000-0000-0000-0000-000000000001','2010-01-01','2020-01-08',null,null,null,'manual',null,'2020-01-08','2020-01-08'),
 ('f6a70000-0000-0000-0000-000000000009','f6a10000-0000-0000-0000-000000000001','Canceled overdue excluded','canceled','urgent',null,'f6a20000-0000-0000-0000-000000000001','2010-01-01',null,'2020-01-09',null,null,'manual',null,'2020-01-09','2020-01-09'),
 ('f6a70000-0000-0000-0000-000000000010','f6a10000-0000-0000-0000-000000000001','Overdue urgent','open','urgent','f6a20000-0000-0000-0000-000000000006','f6a20000-0000-0000-0000-000000000001','2020-01-01',null,null,'campaign','f6a40000-0000-0000-0000-000000000001','manual',null,'2020-01-10','2020-01-10'),
 ('f6a70000-0000-0000-0000-000000000011','f6a10000-0000-0000-0000-000000000001','Overdue inactive','open','normal','f6a20000-0000-0000-0000-000000000013','f6a20000-0000-0000-0000-000000000006','2020-02-01',null,null,'campaign','f6a40000-0000-0000-0000-000000000001','manual',null,'2020-01-11','2020-01-11'),
 ('f6a70000-0000-0000-0000-000000000012','f6a10000-0000-0000-0000-000000000001','Urgent inactive','open','urgent','f6a20000-0000-0000-0000-000000000013','f6a20000-0000-0000-0000-000000000006','2090-02-01',null,null,'campaign','f6a40000-0000-0000-0000-000000000001','manual',null,'2020-01-12','2020-01-12'),
 ('f6a70000-0000-0000-0000-000000000013','f6a10000-0000-0000-0000-000000000001','All three','open','urgent','f6a20000-0000-0000-0000-000000000013','f6a20000-0000-0000-0000-000000000006','2020-03-01',null,null,'campaign','f6a40000-0000-0000-0000-000000000001','manual',null,'2020-01-13','2020-01-13'),
 ('f6a70000-0000-0000-0000-000000000014','f6a10000-0000-0000-0000-000000000001','Finance receipt urgent','open','urgent','f6a20000-0000-0000-0000-000000000003','f6a20000-0000-0000-0000-000000000003',null,null,null,'payment_receipt','f6a60000-0000-0000-0000-000000000001','manual',null,'2020-01-14','2020-01-14'),
 ('f6a70000-0000-0000-0000-000000000015','f6a10000-0000-0000-0000-000000000001','Production urgent','open','urgent','f6a20000-0000-0000-0000-000000000005','f6a20000-0000-0000-0000-000000000005',null,null,null,'production_package','f6a63000-0000-0000-0000-000000000001','automation_handoff',null,'2020-01-15','2020-01-15'),
 ('f6a70000-0000-0000-0000-000000000016','f6a10000-0000-0000-0000-000000000001','Manager personal urgent','open','urgent','f6a20000-0000-0000-0000-000000000004','f6a20000-0000-0000-0000-000000000004',null,null,null,null,null,'manual',null,'2020-01-16','2020-01-16'),
 ('f6a70000-0000-0000-0000-000000000017','f6a10000-0000-0000-0000-000000000001','Peer campaign urgent','open','urgent','f6a20000-0000-0000-0000-000000000007','f6a20000-0000-0000-0000-000000000007',null,null,null,'campaign','f6a40000-0000-0000-0000-000000000002','manual',null,'2020-01-17','2020-01-17'),
 ('f6a70000-0000-0000-0000-000000000018','f6a10000-0000-0000-0000-000000000001','Missing production urgent','open','urgent','f6a20000-0000-0000-0000-000000000004','f6a20000-0000-0000-0000-000000000001',null,null,null,'production_package','f6a63000-0000-0000-0000-000000000099','manual',null,'2020-01-18','2020-01-18'),
 ('f6a70000-0000-0000-0000-000000000019','f6a10000-0000-0000-0000-000000000001','Unavailable inactive','open','normal','f6a20000-0000-0000-0000-000000000014','f6a20000-0000-0000-0000-000000000001',null,null,null,null,null,'manual',null,'2020-01-19','2020-01-19'),
 ('f6a70000-0000-0000-0000-000000000020','f6a10000-0000-0000-0000-000000000001','Active assignee normal','open','normal','f6a20000-0000-0000-0000-000000000006','f6a20000-0000-0000-0000-000000000001',null,null,null,'campaign','f6a40000-0000-0000-0000-000000000001','manual',null,'2020-01-20','2020-01-20'),
 ('f6a70000-0000-0000-0000-000000000022','f6a10000-0000-0000-0000-000000000001','Inactive profile assignee','open','normal','f6a20000-0000-0000-0000-000000000009','f6a20000-0000-0000-0000-000000000001',null,null,null,null,null,'manual',null,'2020-01-20 12:00:00+00','2020-01-20 12:00:00+00'),
 ('f6a70000-0000-0000-0000-000000000021','f6a10000-0000-0000-0000-000000000002','Foreign urgent','open','urgent',null,'f6a20000-0000-0000-0000-000000000012',null,null,null,null,null,'manual',null,'2020-01-21','2020-01-21');

set local role authenticated;
reset "request.jwt.claim.sub";

-- Authentication, selected-Organization, tenant, role, and limits (19-27).
select throws_ok($$select * from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001')$$,
  '28000','AUTH_REQUIRED','unauthenticated caller is denied');
select pg_catalog.set_config('request.jwt.claim.sub','f6a00000-0000-0000-0000-000000000009',true);
select throws_ok($$select * from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001')$$,
  '42501','NOT_AUTHORIZED','inactive Profile is denied');
select pg_catalog.set_config('request.jwt.claim.sub','f6a00000-0000-0000-0000-000000000010',true);
select throws_ok($$select * from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001')$$,
  '42501','NOT_AUTHORIZED','inactive Membership is denied');
select pg_catalog.set_config('request.jwt.claim.sub','f6a00000-0000-0000-0000-000000000011',true);
select throws_ok($$select * from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001')$$,
  '42501','NOT_AUTHORIZED','wrong selected Organization is denied');
select pg_catalog.set_config('request.jwt.claim.sub','f6a00000-0000-0000-0000-000000000012',true);
select throws_ok($$select * from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001')$$,
  '42501','NOT_AUTHORIZED','foreign tenant caller is denied');
select pg_catalog.set_config('request.jwt.claim.sub','f6a00000-0000-0000-0000-000000000008',true);
select throws_ok($$select * from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001')$$,
  '42501','NOT_AUTHORIZED','Advertiser is denied');
select pg_catalog.set_config('request.jwt.claim.sub','f6a00000-0000-0000-0000-000000000001',true);
select throws_ok($$select * from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001',null)$$,
  '22023','TASK_INVALID_INPUT','null limit is rejected');
select throws_ok($$select * from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001',0)$$,
  '22023','TASK_INVALID_INPUT','zero limit is rejected');
select throws_ok($$select * from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001',201)$$,
  '22023','TASK_INVALID_INPUT','limit above 200 is rejected');

-- Visibility parity and explicit role projections (28-39).
select results_eq($$select task_id from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') order by task_id$$,
 $$select task_id from public.get_tasks('f6a10000-0000-0000-0000-000000000001','active',200)
   where is_overdue or priority='urgent' or assignee_display_name like '% (inactive)' order by task_id$$,
 'Owner follow-up visibility exactly matches eligible get_tasks visibility');
select is((select pg_catalog.count(*) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001')),15::bigint,'Owner sees every eligible Organization Task');
select pg_catalog.set_config('request.jwt.claim.sub','f6a00000-0000-0000-0000-000000000002',true);
select results_eq($$select task_id from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') order by task_id$$,
 $$select task_id from public.get_tasks('f6a10000-0000-0000-0000-000000000001','active',200)
   where is_overdue or priority='urgent' or assignee_display_name like '% (inactive)' order by task_id$$,
 'Administrator follow-up visibility exactly matches eligible get_tasks visibility');
select is((select pg_catalog.count(*) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001')),15::bigint,'Administrator sees every eligible Organization Task');
select pg_catalog.set_config('request.jwt.claim.sub','f6a00000-0000-0000-0000-000000000003',true);
select results_eq($$select task_id from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') order by task_id$$,
 $$select task_id from public.get_tasks('f6a10000-0000-0000-0000-000000000001','active',200)
   where is_overdue or priority='urgent' or assignee_display_name like '% (inactive)' order by task_id$$,
 'Finance follow-up visibility exactly matches eligible get_tasks visibility');
select is((select pg_catalog.count(*) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001')),8::bigint,'Finance sees Finance-domain and authorized campaign follow-up only');
select pg_catalog.set_config('request.jwt.claim.sub','f6a00000-0000-0000-0000-000000000004',true);
select results_eq($$select task_id from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') order by task_id$$,
 $$select task_id from public.get_tasks('f6a10000-0000-0000-0000-000000000001','active',200)
   where is_overdue or priority='urgent' or assignee_display_name like '% (inactive)' order by task_id$$,
 'Sales Manager follow-up visibility exactly matches eligible get_tasks visibility');
select is((select pg_catalog.count(*) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001')),8::bigint,'Sales Manager sees coordination and personal follow-up only');
select pg_catalog.set_config('request.jwt.claim.sub','f6a00000-0000-0000-0000-000000000005',true);
select results_eq($$select task_id from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') order by task_id$$,
 $$select task_id from public.get_tasks('f6a10000-0000-0000-0000-000000000001','active',200)
   where is_overdue or priority='urgent' or assignee_display_name like '% (inactive)' order by task_id$$,
 'Designer follow-up visibility exactly matches eligible get_tasks visibility');
select is((select pg_catalog.count(*) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001')),8::bigint,'Designer sees artwork and production follow-up without Finance detail');
select pg_catalog.set_config('request.jwt.claim.sub','f6a00000-0000-0000-0000-000000000006',true);
select results_eq($$select task_id from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') order by task_id$$,
 $$select task_id from public.get_tasks('f6a10000-0000-0000-0000-000000000001','active',200)
   where is_overdue or priority='urgent' or assignee_display_name like '% (inactive)' order by task_id$$,
 'Salesperson follow-up visibility exactly matches eligible get_tasks visibility');
select is((select pg_catalog.count(*) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001')),6::bigint,'Salesperson sees only personal lineage with current entity authority');

-- Eligibility and terminal exclusion (40-49).
select is((select pg_catalog.count(*) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='Open overdue'),0::bigint,'Salesperson does not gain unrelated overdue Task access');
select is((select pg_catalog.count(*) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='In progress overdue'),1::bigint,'in-progress overdue Task is included');
select is((select pg_catalog.count(*) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='Urgent undated'),1::bigint,'urgent undated Task is included');
select pg_catalog.set_config('request.jwt.claim.sub','f6a00000-0000-0000-0000-000000000001',true);
select is((select pg_catalog.count(*) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='Inactive normal undated'),1::bigint,'inactive-assignee normal undated Task is included');
select is((select pg_catalog.count(*) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='High future excluded'),0::bigint,'high non-overdue active Task is excluded');
select is((select pg_catalog.count(*) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='Normal future excluded'),0::bigint,'normal non-overdue active Task is excluded');
select is((select pg_catalog.count(*) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='Unassigned undated excluded'),0::bigint,'unassigned non-overdue Task is excluded');
select is((select pg_catalog.count(*) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='Completed overdue excluded'),0::bigint,'completed overdue-shaped Task is excluded');
select is((select pg_catalog.count(*) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='Canceled overdue excluded'),0::bigint,'canceled overdue-shaped Task is excluded');
select is((select pg_catalog.count(*) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='Active assignee normal'),0::bigint,'active assignee alone does not trigger follow-up');

-- Combined conditions remain one row with independent booleans (50-53).
select results_eq($$select is_overdue,assignee_inactive from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='Overdue urgent'$$,
 $$select true,false$$,'overdue plus urgent appears once with exact booleans');
select results_eq($$select is_overdue,assignee_inactive from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='Overdue inactive'$$,
 $$select true,true$$,'overdue plus inactive appears once with exact booleans');
select results_eq($$select is_overdue,assignee_inactive from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='Urgent inactive'$$,
 $$select false,true$$,'urgent plus inactive appears once with exact booleans');
select results_eq($$select is_overdue,assignee_inactive from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='All three'$$,
 $$select true,true$$,'overdue plus urgent plus inactive appears once with exact booleans');

-- Assignee safety (54-58).
select results_eq($$select assignee_inactive,assignee_display_name from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='In progress overdue'$$,
 $$select false,'Sales Six'::text$$,'active assignee is safely displayed and not inactive');
select is((select assignee_display_name from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='Inactive normal undated'),'Former Member (inactive)','inactive historical name is safely labeled');
select is((select assignee_display_name from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='Unavailable inactive'),'Unavailable member (inactive)','unavailable historical identity receives safe fallback');
select results_eq($$select assignee_inactive,assignee_display_name from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='Inactive profile assignee'$$,
 $$select true,'Inactive Profile (inactive)'::text$$,'inactive Profile is an exact inactive-assignee exception');
select ok(not exists(select 1 from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where assignee_display_name ~ '@|[0-9a-f]{8}-[0-9a-f]{4}'),'assignee displays expose no email or UUID');
select is((select assignee_display_name from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='Open overdue'),null::text,'unassigned overdue Task remains intentionally unassigned');

-- Relation security and capability affordances (59-68).
select is((select related_display_label from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='Urgent undated'),'Autumn Atlas','authorized campaign label is safe');
select pg_catalog.set_config('request.jwt.claim.sub','f6a00000-0000-0000-0000-000000000003',true);
select is((select related_display_label from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='Finance receipt urgent'),'Acme Market payment receipt','Finance receives safe receipt label');
select pg_catalog.set_config('request.jwt.claim.sub','f6a00000-0000-0000-0000-000000000004',true);
select is((select pg_catalog.count(*) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='Finance receipt urgent'),0::bigint,'Sales Manager cannot infer Finance receipt Task');
select pg_catalog.set_config('request.jwt.claim.sub','f6a00000-0000-0000-0000-000000000005',true);
select is((select related_entity_type from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='Production urgent'),'production_package','Designer receives authorized production evidence concept');
select pg_catalog.set_config('request.jwt.claim.sub','f6a00000-0000-0000-0000-000000000001',true);
select results_eq($$select related_entity_type,related_display_label from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='Missing production urgent'$$,
 $$select null::text,null::text$$,'Owner visible Task safely coarsens unavailable relation');
select pg_catalog.set_config('request.jwt.claim.sub','f6a00000-0000-0000-0000-000000000005',true);
select is((select pg_catalog.count(*) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='Missing production urgent'),0::bigint,'hidden production relation does not become a Designer side channel');
select pg_catalog.set_config('request.jwt.claim.sub','f6a00000-0000-0000-0000-000000000006',true);
select is((select pg_catalog.count(*) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='Peer campaign urgent'),0::bigint,'Salesperson cannot infer peer-assigned campaign follow-up');
select is((select pg_catalog.count(*) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where title='Urgent undated'),1::bigint,'Salesperson retains own lineage with current relation authority');
select pg_catalog.set_config('request.jwt.claim.sub','f6a00000-0000-0000-0000-000000000001',true);
select ok(not exists(select 1 from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where related_display_label ~* '[0-9a-f]{8}-[0-9a-f]{4}'),'relation labels expose no UUID evidence');
select ok(not exists(select 1 from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where not can_reassign),'every returned active visible Task has accepted reassignment affordance');
select ok(not exists(select 1 from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where not can_complete),'every returned active visible Task has accepted completion affordance');

-- Deterministic order, uniqueness, limit-after-order, tenancy, lifecycle (69-76).
select results_eq($$select title from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001')$$,
 array['Open overdue','In progress overdue','Overdue urgent','Overdue inactive','All three',
 'Urgent inactive','Inactive normal undated','Unavailable inactive',
 'Inactive profile assignee','Urgent undated',
 'Finance receipt urgent','Production urgent','Manager personal urgent','Peer campaign urgent',
 'Missing production urgent']::text[],
 'ordering is overdue oldest-due, inactive, urgent, due NULL-last, oldest-created, Task UUID');
select is((select pg_catalog.count(distinct task_id) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001')),(select pg_catalog.count(*) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001')),'follow-up returns one row per Task');
select is((select pg_catalog.count(*) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001')),(select pg_catalog.count(*) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001',100)),'default limit is exactly 100');
select is((select title from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001',1)),'Open overdue','limit one is applied after ordering');
select is((select pg_catalog.count(*) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001',200)),15::bigint,'maximum limit 200 is accepted without hidden total');
select is((select pg_catalog.count(*) from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where task_id='f6a70000-0000-0000-0000-000000000021'),0::bigint,'foreign tenant Task is excluded');
select ok(not exists(select 1 from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001') where status not in ('open','in_progress')),'only active lifecycle statuses are returned');
select is((select title from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001',1)),(select title from public.get_task_operational_follow_up('f6a10000-0000-0000-0000-000000000001',200) limit 1),'ordering occurs before every accepted limit');

select * from finish();
rollback;

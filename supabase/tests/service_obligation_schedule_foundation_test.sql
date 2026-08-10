begin;
create extension if not exists pgtap;
select no_plan();

-- Exact persistence contract and deliberate non-persistence boundaries.
select has_table('public','service_obligations','Service Obligation table exists');
select columns_are('public','service_obligations',array[
  'id','organization_id','client_service_id','code','title','description',
  'status','schedule_type','anchor_on','created_at','updated_at'
],'Obligation schema is exact');
select col_type_is('public','service_obligations','id','uuid','id is uuid');
select col_type_is('public','service_obligations','organization_id','uuid','tenant id is uuid');
select col_type_is('public','service_obligations','client_service_id','uuid','parent id is uuid');
select col_type_is('public','service_obligations','code','text','code is text');
select col_type_is('public','service_obligations','title','text','title is text');
select col_type_is('public','service_obligations','description','text','description is text');
select col_type_is('public','service_obligations','status','text','lifecycle is closed text');
select col_type_is('public','service_obligations','schedule_type','text','schedule type is closed text');
select col_type_is('public','service_obligations','anchor_on','date','anchor is a calendar date');
select col_type_is('public','service_obligations','created_at','timestamp with time zone','creation is evidence time');
select col_type_is('public','service_obligations','updated_at','timestamp with time zone','update is evidence time');
select col_default_is('public','service_obligations','status','draft','new obligations default Draft');
select col_is_null('public','service_obligations','description','description is nullable');
select fk_ok('public','service_obligations',array['organization_id','client_service_id'],'public','client_services',array['organization_id','id'],'parent lineage is tenant-safe');
select has_index('public','service_obligations','service_obligations_organization_id_key','tenant identity is unique');
select has_index('public','service_obligations','service_obligations_service_code_key','code is stable within Client Service');
select has_index('public','service_obligations','service_obligations_service_status_read_idx','parent/status reads are indexed');
select has_trigger('public','service_obligations','service_obligations_validate_mutation','lifecycle and schedule immutability are guarded');
select has_trigger('public','service_obligations','service_obligations_set_updated_at','updates use repository timestamps');
select hasnt_column('public','service_obligations','assignee_membership_id','no assignee exists');
select hasnt_column('public','service_obligations','primary_owner_membership_id','no direct owner exists');
select hasnt_column('public','service_obligations','task_id','no Task link exists');
select hasnt_column('public','service_obligations','price','no price exists');
select hasnt_column('public','service_obligations','billing','no billing exists');
select hasnt_column('public','service_obligations','configuration','no generic configuration exists');
select hasnt_column('public','service_obligations','cron','no cron exists');
select hasnt_column('public','service_obligations','occurrence_id','G3A definition row does not embed later G3B occurrences');

select has_table('public','service_obligation_events','Obligation events exist');
select columns_are('public','service_obligation_events',array[
  'id','organization_id','service_obligation_id','actor_membership_id',
  'event_type','previous_values','new_values','created_at'
],'event schema is exact');
select fk_ok('public','service_obligation_events',array['organization_id','service_obligation_id'],'public','service_obligations',array['organization_id','id'],'event obligation lineage is tenant-safe');
select fk_ok('public','service_obligation_events',array['organization_id','actor_membership_id'],'public','organization_memberships',array['organization_id','id'],'event actor lineage is tenant-safe');
select has_index('public','service_obligation_events','service_obligation_events_chronology_idx','event chronology is indexed');
select has_trigger('public','service_obligation_events','service_obligation_events_reject_mutation','events are immutable');

select has_table('public','service_obligation_operations','operation evidence exists');
select columns_are('public','service_obligation_operations',array[
  'organization_id','operation_id','service_obligation_id','command_type',
  'request_fingerprint_sha256_checksum','service_obligation_event_id',
  'result_snapshot','created_at'
],'operation schema is exact');
select fk_ok('public','service_obligation_operations',array['organization_id','service_obligation_id'],'public','service_obligations',array['organization_id','id'],'operation obligation lineage is tenant-safe');
select fk_ok('public','service_obligation_operations',array['organization_id','service_obligation_id','service_obligation_event_id'],'public','service_obligation_events',array['organization_id','service_obligation_id','id'],'operation event lineage is exact');
select has_index('public','service_obligation_operations','service_obligation_operations_pkey','Organization operation UUID is replay key');
select has_index('public','service_obligation_operations','service_obligation_operations_chronology_idx','operation chronology is indexed');
select has_trigger('public','service_obligation_operations','service_obligation_operations_reject_mutation','operations are immutable');

select ok((select relrowsecurity from pg_catalog.pg_class where oid='public.service_obligations'::regclass),'Obligation RLS enabled');
select ok((select relrowsecurity from pg_catalog.pg_class where oid='public.service_obligation_events'::regclass),'event RLS enabled');
select ok((select relrowsecurity from pg_catalog.pg_class where oid='public.service_obligation_operations'::regclass),'operation RLS enabled');
select policies_are('public','service_obligations',array[]::text[],'Obligations have zero policies');
select policies_are('public','service_obligation_events',array[]::text[],'events have zero policies');
select policies_are('public','service_obligation_operations',array[]::text[],'operations have zero policies');
select table_privs_are('public',table_name,role_name,array[]::text[],role_name||' has zero privileges on '||table_name)
from (values ('service_obligations'),('service_obligation_events'),('service_obligation_operations')) tables(table_name)
cross join (values ('anon'),('authenticated'),('service_role')) roles(role_name);
select ok(not exists(
  select 1 from pg_catalog.pg_class relation
  cross join lateral pg_catalog.aclexplode(coalesce(relation.relacl,pg_catalog.acldefault('r',relation.relowner))) privilege
  where relation.oid=('public.'||table_name)::regclass and privilege.grantee=0
),'PUBLIC has zero privileges on '||table_name)
from (values ('service_obligations'),('service_obligation_events'),('service_obligation_operations')) tables(table_name);
select is((select pg_catalog.pg_get_userbyid(relowner) from pg_catalog.pg_class where oid=('public.'||table_name)::regclass),'postgres',table_name||' is postgres-owned')
from (values ('service_obligations'),('service_obligation_events'),('service_obligation_operations')) tables(table_name);

select has_function('public','get_service_obligations',array['uuid','uuid','text','integer'],'read RPC exists');
select has_function('public','create_service_obligation',array['uuid','uuid','uuid','text','text','text','text','date'],'create RPC exists');
select has_function('public','update_service_obligation',array['uuid','uuid','uuid','text','text','text','date'],'update RPC exists');
select has_function('public','activate_service_obligation',array['uuid','uuid','uuid'],'activate RPC exists');
select has_function('public','retire_service_obligation',array['uuid','uuid','uuid'],'retire RPC exists');
select has_function('public','is_service_obligation_scheduled_on',array['text','date','date'],'schedule predicate exists');
select has_function('public','next_service_obligation_due_on',array['text','date','date'],'next schedule helper exists');
select is(pg_catalog.pg_get_function_result('public.get_service_obligations(uuid,uuid,text,integer)'::regprocedure),'TABLE(service_obligation_id uuid, code text, title text, description text, status text, schedule_type text, anchor_on date, next_due_on date, created_at timestamp with time zone, updated_at timestamp with time zone, can_edit boolean, can_activate boolean, can_retire boolean)','read DTO is exact and safe');
select is(pg_catalog.pg_get_function_result('public.create_service_obligation(uuid,uuid,uuid,text,text,text,text,date)'::regprocedure),'TABLE(service_obligation_id uuid, code text, title text, description text, status text, schedule_type text, anchor_on date, created_at timestamp with time zone, updated_at timestamp with time zone, replayed boolean)','command DTO is exact and safe');
select function_privs_are('public',function_name,arg_types,'authenticated',array['EXECUTE'],function_name||' is authenticated-only callable')
from (values
 ('get_service_obligations',array['uuid','uuid','text','integer']::text[]),
 ('create_service_obligation',array['uuid','uuid','uuid','text','text','text','text','date']::text[]),
 ('update_service_obligation',array['uuid','uuid','uuid','text','text','text','date']::text[]),
 ('activate_service_obligation',array['uuid','uuid','uuid']::text[]),
 ('retire_service_obligation',array['uuid','uuid','uuid']::text[])
) functions(function_name,arg_types);
select function_privs_are('public',function_name,arg_types,'service_role',array[]::text[],function_name||' gives service_role no authority')
from (values
 ('get_service_obligations',array['uuid','uuid','text','integer']::text[]),
 ('create_service_obligation',array['uuid','uuid','uuid','text','text','text','text','date']::text[]),
 ('update_service_obligation',array['uuid','uuid','uuid','text','text','text','date']::text[]),
 ('activate_service_obligation',array['uuid','uuid','uuid']::text[]),
 ('retire_service_obligation',array['uuid','uuid','uuid']::text[])
) functions(function_name,arg_types);
select function_privs_are('public',function_name,arg_types,'authenticated',array[]::text[],function_name||' remains internal')
from (values
 ('is_service_obligation_scheduled_on',array['text','date','date']::text[]),
 ('next_service_obligation_due_on',array['text','date','date']::text[])
) functions(function_name,arg_types);
select is((select prosecdef from pg_catalog.pg_proc where oid=function_name::regprocedure),true,function_name||' is SECURITY DEFINER')
from (values
 ('public.get_service_obligations(uuid,uuid,text,integer)'),
 ('public.create_service_obligation(uuid,uuid,uuid,text,text,text,text,date)'),
 ('public.update_service_obligation(uuid,uuid,uuid,text,text,text,date)'),
 ('public.activate_service_obligation(uuid,uuid,uuid)'),
 ('public.retire_service_obligation(uuid,uuid,uuid)')
) functions(function_name);
select is((select pg_catalog.pg_get_userbyid(proowner) from pg_catalog.pg_proc where oid=function_name::regprocedure),'postgres',function_name||' is postgres-owned')
from (values
 ('public.get_service_obligations(uuid,uuid,text,integer)'),
 ('public.create_service_obligation(uuid,uuid,uuid,text,text,text,text,date)'),
 ('public.update_service_obligation(uuid,uuid,uuid,text,text,text,date)'),
 ('public.activate_service_obligation(uuid,uuid,uuid)'),
 ('public.retire_service_obligation(uuid,uuid,uuid)')
) functions(function_name);
select is((select proconfig from pg_catalog.pg_proc where oid=function_name::regprocedure),array['search_path=""']::text[],function_name||' has empty search path')
from (values
 ('public.get_service_obligations(uuid,uuid,text,integer)'),
 ('public.create_service_obligation(uuid,uuid,uuid,text,text,text,text,date)'),
 ('public.update_service_obligation(uuid,uuid,uuid,text,text,text,date)'),
 ('public.activate_service_obligation(uuid,uuid,uuid)'),
 ('public.retire_service_obligation(uuid,uuid,uuid)')
) functions(function_name);
select is((select count(*)::integer from pg_catalog.pg_proc where pronamespace='public'::regnamespace and proname=function_name),1,function_name||' has one overload')
from (values ('get_service_obligations'),('create_service_obligation'),('update_service_obligation'),('activate_service_obligation'),('retire_service_obligation')) functions(function_name);
select policies_are('storage','objects',array['artwork_asset_intakes_exact_insert'],'Storage policy inventory is unchanged');

-- Deterministic pure recurrence semantics.
select is(public.next_service_obligation_due_on('one_time','2025-01-15','2025-01-01'),'2025-01-15'::date,'one-time before anchor returns anchor');
select is(public.next_service_obligation_due_on('one_time','2025-01-15','2025-01-15'),'2025-01-15'::date,'one-time on anchor returns anchor');
select is(public.next_service_obligation_due_on('one_time','2025-01-15','2025-01-16'),null::date,'one-time after anchor has no future schedule');
select ok(public.is_service_obligation_scheduled_on('one_time','2025-01-15','2025-01-15'),'one-time anchor is scheduled');
select ok(not public.is_service_obligation_scheduled_on('one_time','2025-01-15','2025-01-16'),'one-time other date is not scheduled');
select is(public.next_service_obligation_due_on('weekly','2025-01-01','2025-01-01'),'2025-01-01'::date,'weekly anchor');
select is(public.next_service_obligation_due_on('weekly','2025-01-01','2025-01-02'),'2025-01-08'::date,'weekly intermediate date advances');
select is(public.next_service_obligation_due_on('weekly','2025-01-01','2025-01-08'),'2025-01-08'::date,'weekly plus seven');
select is(public.next_service_obligation_due_on('weekly','2025-01-01','2025-01-09'),'2025-01-15'::date,'weekly plus fourteen');
select ok(public.is_service_obligation_scheduled_on('weekly','2025-01-01','2025-01-15'),'weekly plus fourteen scheduled');
select ok(not public.is_service_obligation_scheduled_on('weekly','2025-01-01','2025-01-14'),'weekly intermediate invalid');

select results_eq(
  $$select public.next_service_obligation_due_on('monthly',anchor_on,on_or_after)::text from (values
    ('2024-01-28'::date,'2024-02-01'::date),
    ('2024-01-29'::date,'2024-02-01'::date),
    ('2024-01-30'::date,'2024-02-01'::date),
    ('2024-01-31'::date,'2024-02-01'::date),
    ('2025-01-28'::date,'2025-02-01'::date),
    ('2025-01-29'::date,'2025-02-01'::date),
    ('2025-01-30'::date,'2025-02-01'::date),
    ('2025-01-31'::date,'2025-02-01'::date)
  ) cases(anchor_on,on_or_after)$$,
  $$values ('2024-02-28'),('2024-02-29'),('2024-02-29'),('2024-02-29'),
    ('2025-02-28'),('2025-02-28'),('2025-02-28'),('2025-02-28')$$,
  '28th through 31st clamp correctly in leap and non-leap February'
);
select is(public.next_service_obligation_due_on('monthly','2024-01-31','2024-03-01'),'2024-03-31'::date,'January 31 returns March 31 after February clamp without drift');
select is(public.next_service_obligation_due_on('monthly','2024-01-31','2024-04-01'),'2024-04-30'::date,'31st clamps in a 30-day month');
select is(public.next_service_obligation_due_on('monthly','2024-01-30','2024-03-01'),'2024-03-30'::date,'January 30 returns March 30 without drift');
select is(public.next_service_obligation_due_on('monthly','2024-12-31','2025-01-01'),'2025-01-31'::date,'monthly schedule crosses year boundary');
select is(public.next_service_obligation_due_on('monthly','2024-02-29','2025-02-01'),'2025-02-28'::date,'leap-day anchor clamps in following non-leap February');
select is(public.next_service_obligation_due_on('monthly','2024-02-29','2028-02-01'),'2028-02-29'::date,'leap-day anchor returns February 29 in later leap year');
select ok(public.is_service_obligation_scheduled_on('monthly','2024-01-31','2024-02-29'),'clamped leap February date is scheduled');
select ok(public.is_service_obligation_scheduled_on('monthly','2024-01-31','2024-03-31'),'original day returns after clamp');
select ok(not public.is_service_obligation_scheduled_on('monthly','2024-01-31','2024-03-29'),'clamp never causes drift');
select throws_ok($$select public.next_service_obligation_due_on('quarterly','2025-01-01','2025-01-01')$$,'22023','SERVICE_OBLIGATION_INVALID_INPUT','unknown schedule type rejected');

-- Two tenants and every Organization role used by the projection.
insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at) values
 ('f3100000-0000-4000-8000-000000000001','owner-g3a@example.com','x','{}',now(),now()),
 ('f3100000-0000-4000-8000-000000000002','admin-g3a@example.com','x','{}',now(),now()),
 ('f3100000-0000-4000-8000-000000000003','manager-g3a@example.com','x','{}',now(),now()),
 ('f3100000-0000-4000-8000-000000000004','sales-g3a@example.com','x','{}',now(),now()),
 ('f3100000-0000-4000-8000-000000000005','finance-g3a@example.com','x','{}',now(),now()),
 ('f3100000-0000-4000-8000-000000000006','designer-g3a@example.com','x','{}',now(),now()),
 ('f3100000-0000-4000-8000-000000000007','external-g3a@example.com','x','{}',now(),now()),
 ('f3100000-0000-4000-8000-000000000008','other-g3a@example.com','x','{}',now(),now());
insert into public.organizations(id,name,timezone) values
 ('f3200000-0000-4000-8000-000000000001','G3A A','Pacific/Kiritimati'),
 ('f3200000-0000-4000-8000-000000000002','G3A B','America/New_York');
insert into public.organization_memberships(id,organization_id,user_id,role,status) values
 ('f3300000-0000-4000-8000-000000000001','f3200000-0000-4000-8000-000000000001','f3100000-0000-4000-8000-000000000001','owner','active'),
 ('f3300000-0000-4000-8000-000000000002','f3200000-0000-4000-8000-000000000001','f3100000-0000-4000-8000-000000000002','administrator','active'),
 ('f3300000-0000-4000-8000-000000000003','f3200000-0000-4000-8000-000000000001','f3100000-0000-4000-8000-000000000003','sales_manager','active'),
 ('f3300000-0000-4000-8000-000000000004','f3200000-0000-4000-8000-000000000001','f3100000-0000-4000-8000-000000000004','salesperson','active'),
 ('f3300000-0000-4000-8000-000000000005','f3200000-0000-4000-8000-000000000001','f3100000-0000-4000-8000-000000000005','finance','active'),
 ('f3300000-0000-4000-8000-000000000006','f3200000-0000-4000-8000-000000000001','f3100000-0000-4000-8000-000000000006','designer','active'),
 ('f3300000-0000-4000-8000-000000000007','f3200000-0000-4000-8000-000000000001','f3100000-0000-4000-8000-000000000007','advertiser','active'),
 ('f3300000-0000-4000-8000-000000000008','f3200000-0000-4000-8000-000000000002','f3100000-0000-4000-8000-000000000008','owner','active');
insert into public.profiles(id,display_name,normalized_email,active_organization_id,status) values
 ('f3100000-0000-4000-8000-000000000001','G3A Owner','owner-g3a@example.com','f3200000-0000-4000-8000-000000000001','active'),
 ('f3100000-0000-4000-8000-000000000002','G3A Admin','admin-g3a@example.com','f3200000-0000-4000-8000-000000000001','active'),
 ('f3100000-0000-4000-8000-000000000003','G3A Manager','manager-g3a@example.com','f3200000-0000-4000-8000-000000000001','active'),
 ('f3100000-0000-4000-8000-000000000004','G3A Sales','sales-g3a@example.com','f3200000-0000-4000-8000-000000000001','active'),
 ('f3100000-0000-4000-8000-000000000005','G3A Finance','finance-g3a@example.com','f3200000-0000-4000-8000-000000000001','active'),
 ('f3100000-0000-4000-8000-000000000006','G3A Designer','designer-g3a@example.com','f3200000-0000-4000-8000-000000000001','active'),
 ('f3100000-0000-4000-8000-000000000007','G3A External','external-g3a@example.com','f3200000-0000-4000-8000-000000000001','active'),
 ('f3100000-0000-4000-8000-000000000008','G3A Other','other-g3a@example.com','f3200000-0000-4000-8000-000000000002','active')
on conflict(id) do update set display_name=excluded.display_name,active_organization_id=excluded.active_organization_id,status=excluded.status;
insert into public.clients(id,organization_id,name,normalized_name,status,primary_account_owner_membership_id) values
 ('f3400000-0000-4000-8000-000000000001','f3200000-0000-4000-8000-000000000001','G3A Client','g3a client','active','f3300000-0000-4000-8000-000000000004'),
 ('f3400000-0000-4000-8000-000000000002','f3200000-0000-4000-8000-000000000001','G3A Other Client','g3a other client','active',null),
 ('f3400000-0000-4000-8000-000000000003','f3200000-0000-4000-8000-000000000002','G3A Tenant B','g3a tenant b','active',null);
insert into public.service_definitions(id,organization_id,code,name,status) values
 ('f3500000-0000-4000-8000-000000000001','f3200000-0000-4000-8000-000000000001','g3a_service','G3A Service','active'),
 ('f3500000-0000-4000-8000-000000000002','f3200000-0000-4000-8000-000000000001','g3a_retired','G3A Retired Service','retired'),
 ('f3500000-0000-4000-8000-000000000004','f3200000-0000-4000-8000-000000000001','g3a_draft_parent','G3A Draft Parent','active'),
 ('f3500000-0000-4000-8000-000000000003','f3200000-0000-4000-8000-000000000002','g3a_other','G3A Other','active');
insert into public.client_services(id,organization_id,client_id,service_definition_id,status,primary_owner_membership_id,started_on,ended_on) values
 ('f3600000-0000-4000-8000-000000000001','f3200000-0000-4000-8000-000000000001','f3400000-0000-4000-8000-000000000001','f3500000-0000-4000-8000-000000000001','active','f3300000-0000-4000-8000-000000000001',current_date-10,null),
 ('f3600000-0000-4000-8000-000000000002','f3200000-0000-4000-8000-000000000001','f3400000-0000-4000-8000-000000000001','f3500000-0000-4000-8000-000000000002','active','f3300000-0000-4000-8000-000000000001',current_date-10,null),
 ('f3600000-0000-4000-8000-000000000003','f3200000-0000-4000-8000-000000000001','f3400000-0000-4000-8000-000000000002','f3500000-0000-4000-8000-000000000001','paused','f3300000-0000-4000-8000-000000000001',current_date-10,null),
 ('f3600000-0000-4000-8000-000000000004','f3200000-0000-4000-8000-000000000001','f3400000-0000-4000-8000-000000000002','f3500000-0000-4000-8000-000000000004','draft',null,null,null),
 ('f3600000-0000-4000-8000-000000000005','f3200000-0000-4000-8000-000000000001','f3400000-0000-4000-8000-000000000002','f3500000-0000-4000-8000-000000000001','ended',null,null,current_date),
 ('f3600000-0000-4000-8000-000000000006','f3200000-0000-4000-8000-000000000002','f3400000-0000-4000-8000-000000000003','f3500000-0000-4000-8000-000000000003','active','f3300000-0000-4000-8000-000000000008',current_date-1,null);

-- Closed constraints reject unsafe definitions even for trusted SQL owners.
select throws_ok($$insert into public.service_obligations(organization_id,client_service_id,code,title,schedule_type,anchor_on) values('f3200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000001','Bad Code','Title','monthly','2025-01-01')$$,'23514',null,'code grammar enforced');
select throws_ok($$insert into public.service_obligations(organization_id,client_service_id,code,title,schedule_type,anchor_on) values('f3200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000001','bad_title','<unsafe>','monthly','2025-01-01')$$,'23514',null,'unsafe title rejected');
select throws_ok($$insert into public.service_obligations(organization_id,client_service_id,code,title,description,schedule_type,anchor_on) values('f3200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000001','bad_description','Title',E'bad\ntext','monthly','2025-01-01')$$,'23514',null,'control-bearing description rejected');
select throws_ok($$insert into public.service_obligations(organization_id,client_service_id,code,title,status,schedule_type,anchor_on) values('f3200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000001','bad_status','Title','paused','monthly','2025-01-01')$$,'23514',null,'unknown lifecycle rejected');
select throws_ok($$insert into public.service_obligations(organization_id,client_service_id,code,title,schedule_type,anchor_on) values('f3200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000001','bad_schedule','Title','quarterly','2025-01-01')$$,'23514',null,'unknown schedule rejected');

-- Test-only inspection grants follow the already-proven zero-privilege checks
-- and roll back with this file.
grant select on public.service_obligations,
  public.service_obligation_events,
  public.service_obligation_operations to authenticated;
create function public.g3a_test_obligation_id(p_code text)
returns uuid language sql stable security definer set search_path = '' as $$
  select obligation.id from public.service_obligations as obligation
  where obligation.organization_id = 'f3200000-0000-4000-8000-000000000001'
    and obligation.code = p_code
$$;
grant execute on function public.g3a_test_obligation_id(text) to authenticated;
create function public.g3a_test_last_event(p_code text)
returns text language sql stable security definer set search_path = '' as $$
  select event.event_type
  from public.service_obligation_events as event
  join public.service_obligations as obligation
    on obligation.organization_id = event.organization_id
    and obligation.id = event.service_obligation_id
  where obligation.organization_id = 'f3200000-0000-4000-8000-000000000001'
    and obligation.code = p_code
  order by event.created_at desc, event.id desc limit 1
$$;
create function public.g3a_test_operation_count(p_operation_id uuid)
returns bigint language sql stable security definer set search_path = '' as $$
  select count(*) from public.service_obligation_operations as operation
  where operation.organization_id = 'f3200000-0000-4000-8000-000000000001'
    and operation.operation_id = p_operation_id
$$;
grant execute on function public.g3a_test_last_event(text),
  public.g3a_test_operation_count(uuid) to authenticated;

-- Owner command flow: canonicalization, replay, conflict, update, activation.
set local role authenticated;
set local "request.jwt.claim.sub"='f3100000-0000-4000-8000-000000000001';
select lives_ok($$select * from public.create_service_obligation('f3200000-0000-4000-8000-000000000001','f3700000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000001','monthly_review','  Monthly Review  ','  Review delivery.  ','monthly','2024-01-31')$$,'Owner creates Draft');
select is((select status from public.create_service_obligation('f3200000-0000-4000-8000-000000000001','f3700000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000001','monthly_review','  Monthly Review  ','  Review delivery.  ','monthly','2024-01-31')),'draft','exact replay returns original Draft');
select ok((select replayed from public.create_service_obligation('f3200000-0000-4000-8000-000000000001','f3700000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000001','monthly_review','  Monthly Review  ','  Review delivery.  ','monthly','2024-01-31')),'exact replay is explicit');
select throws_ok($$select * from public.create_service_obligation('f3200000-0000-4000-8000-000000000001','f3700000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000001','changed','Changed',null,'weekly','2024-01-01')$$,'55000','SERVICE_OBLIGATION_OPERATION_CONFLICT','changed request conflicts');
select throws_ok($$select * from public.create_service_obligation('f3200000-0000-4000-8000-000000000001','f3700000-0000-4000-8000-000000000002','f3600000-0000-4000-8000-000000000001','monthly_review','Duplicate',null,'weekly','2024-01-01')$$,'23505','SERVICE_OBLIGATION_CODE_CONFLICT','duplicate parent/code rejected');
select lives_ok($$select * from public.update_service_obligation('f3200000-0000-4000-8000-000000000001',public.g3a_test_obligation_id('monthly_review'),'f3700000-0000-4000-8000-000000000003','Updated Review',null,'weekly','2024-02-01')$$,'Draft details and schedule update together');
select is(public.g3a_test_last_event('monthly_review'),'schedule_updated','one mixed Draft update emits one explicit schedule event');
select lives_ok($$select * from public.activate_service_obligation('f3200000-0000-4000-8000-000000000001',public.g3a_test_obligation_id('monthly_review'),'f3700000-0000-4000-8000-000000000004')$$,'Owner activates under active parent');
select throws_ok($$select * from public.update_service_obligation('f3200000-0000-4000-8000-000000000001',public.g3a_test_obligation_id('monthly_review'),'f3700000-0000-4000-8000-000000000005','Changed Active',null,'monthly','2024-02-01')$$,'55000','SERVICE_OBLIGATION_SCHEDULE_IMMUTABLE','active schedule is immutable');
select lives_ok($$select * from public.update_service_obligation('f3200000-0000-4000-8000-000000000001',public.g3a_test_obligation_id('monthly_review'),'f3700000-0000-4000-8000-000000000006','Changed Active',null,'weekly','2024-02-01')$$,'Owner may edit active details');
select is(public.g3a_test_operation_count('f3700000-0000-4000-8000-000000000005'),0::bigint,'failed active schedule update consumes no operation');

-- Parent Draft/Paused/Ended and catalog-retirement semantics.
select lives_ok($$select * from public.create_service_obligation('f3200000-0000-4000-8000-000000000001','f3700000-0000-4000-8000-000000000007','f3600000-0000-4000-8000-000000000003','paused_draft','Paused Draft',null,'weekly','2025-01-01')$$,'paused parent may hold new Draft');
select throws_ok($$select * from public.activate_service_obligation('f3200000-0000-4000-8000-000000000001',public.g3a_test_obligation_id('paused_draft'),'f3700000-0000-4000-8000-000000000008')$$,'55000','SERVICE_OBLIGATION_INVALID_STATE','paused parent cannot activate');
select lives_ok($$select * from public.create_service_obligation('f3200000-0000-4000-8000-000000000001','f3700000-0000-4000-8000-000000000009','f3600000-0000-4000-8000-000000000004','parent_draft','Parent Draft',null,'one_time','2025-01-01')$$,'Draft parent may hold Draft obligation');
select throws_ok($$select * from public.activate_service_obligation('f3200000-0000-4000-8000-000000000001',public.g3a_test_obligation_id('parent_draft'),'f3700000-0000-4000-8000-000000000010')$$,'55000','SERVICE_OBLIGATION_INVALID_STATE','Draft parent cannot activate');
select throws_ok($$select * from public.create_service_obligation('f3200000-0000-4000-8000-000000000001','f3700000-0000-4000-8000-000000000011','f3600000-0000-4000-8000-000000000005','ended_new','Ended New',null,'one_time','2025-01-01')$$,'55000','SERVICE_OBLIGATION_PARENT_INVALID_STATE','Ended parent rejects creation');
select lives_ok($$select * from public.create_service_obligation('f3200000-0000-4000-8000-000000000001','f3700000-0000-4000-8000-000000000012','f3600000-0000-4000-8000-000000000002','retired_catalog','Retired Catalog Commitment',null,'monthly','2024-02-29')$$,'active relationship may define obligation after catalog retirement');
select lives_ok($$select * from public.activate_service_obligation('f3200000-0000-4000-8000-000000000001',public.g3a_test_obligation_id('retired_catalog'),'f3700000-0000-4000-8000-000000000013')$$,'catalog retirement does not rewrite active relationship compatibility');

-- Sales Manager prepares Drafts only; Finance, Designer, external are denied.
set local "request.jwt.claim.sub"='f3100000-0000-4000-8000-000000000003';
select lives_ok($$select * from public.create_service_obligation('f3200000-0000-4000-8000-000000000001','f3700000-0000-4000-8000-000000000014','f3600000-0000-4000-8000-000000000001','manager_draft','Manager Draft',null,'weekly','2025-01-01')$$,'Sales Manager creates Draft');
select lives_ok($$select * from public.update_service_obligation('f3200000-0000-4000-8000-000000000001',public.g3a_test_obligation_id('manager_draft'),'f3700000-0000-4000-8000-000000000015','Manager Updated',null,'monthly','2025-01-31')$$,'Sales Manager edits Draft');
select throws_ok($$select * from public.update_service_obligation('f3200000-0000-4000-8000-000000000001',public.g3a_test_obligation_id('monthly_review'),'f3700000-0000-4000-8000-000000000016','Manager Active Edit',null,'weekly','2024-02-01')$$,'55000','SERVICE_OBLIGATION_INVALID_STATE','Sales Manager cannot edit Active');
select throws_ok($$select * from public.activate_service_obligation('f3200000-0000-4000-8000-000000000001',public.g3a_test_obligation_id('manager_draft'),'f3700000-0000-4000-8000-000000000017')$$,'42501','NOT_AUTHORIZED','Sales Manager cannot activate');
select throws_ok($$select * from public.retire_service_obligation('f3200000-0000-4000-8000-000000000001',public.g3a_test_obligation_id('manager_draft'),'f3700000-0000-4000-8000-000000000018')$$,'42501','NOT_AUTHORIZED','Sales Manager cannot retire');
set local "request.jwt.claim.sub"='f3100000-0000-4000-8000-000000000005';
select throws_ok($$select * from public.get_service_obligations('f3200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000001','all',100)$$,'42501','NOT_AUTHORIZED','Finance has no generic read');
set local "request.jwt.claim.sub"='f3100000-0000-4000-8000-000000000006';
select throws_ok($$select * from public.get_service_obligations('f3200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000001','all',100)$$,'42501','NOT_AUTHORIZED','Designer has no generic read');
set local "request.jwt.claim.sub"='f3100000-0000-4000-8000-000000000007';
select throws_ok($$select * from public.get_service_obligations('f3200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000001','all',100)$$,'42501','NOT_AUTHORIZED','external role denied');

-- Owner/Admin projection and Salesperson account-owned Active-only projection.
set local "request.jwt.claim.sub"='f3100000-0000-4000-8000-000000000001';
select ok((select bool_and(can_retire) from public.get_service_obligations('f3200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000001','current',100)),'Owner current rows are retire-capable');
select ok((select next_due_on is not null from public.get_service_obligations('f3200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000001','current',100) where code='monthly_review'),'read derives a next date from Organization-local today');
set local "request.jwt.claim.sub"='f3100000-0000-4000-8000-000000000002';
select ok((select count(*) > 0 from public.get_service_obligations('f3200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000001','all',100)),'Administrator projection matches Owner visibility');
set local "request.jwt.claim.sub"='f3100000-0000-4000-8000-000000000004';
select results_eq($$select status from public.get_service_obligations('f3200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000001','all',100)$$,$$values ('active'::text)$$,'account-owning Salesperson sees Active identity only');
select is((select count(*) from public.get_service_obligations('f3200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000003','all',100)),0::bigint,'Salesperson sees no hidden rows for unowned Client');

-- Retirement remains cleanup-capable, terminal, and does not alter parent.
set local "request.jwt.claim.sub"='f3100000-0000-4000-8000-000000000001';
select lives_ok($$select * from public.retire_service_obligation('f3200000-0000-4000-8000-000000000001',public.g3a_test_obligation_id('manager_draft'),'f3700000-0000-4000-8000-000000000019')$$,'Owner retires Draft');
select lives_ok($$select * from public.retire_service_obligation('f3200000-0000-4000-8000-000000000001',public.g3a_test_obligation_id('monthly_review'),'f3700000-0000-4000-8000-000000000020')$$,'Owner retires Active');
select lives_ok($$select * from public.create_service_obligation('f3200000-0000-4000-8000-000000000001','f3700000-0000-4000-8000-000000000021','f3600000-0000-4000-8000-000000000001','timezone_draft','Timezone Draft',null,'one_time','2020-01-15')$$,'Owner creates one-time Draft for calendar validation');
select is((select next_due_on from public.get_service_obligations('f3200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000001','current',100) where code='timezone_draft'),'2020-01-15'::date,'past one-time anchor remains due without claiming completion');
reset role;
select is((select status from public.client_services where id='f3600000-0000-4000-8000-000000000001'),'active','retirement never alters parent service');
select throws_ok($$update public.service_obligations set title='Cannot Edit' where code='monthly_review'$$,'55000','SERVICE_OBLIGATION_INVALID_STATE','Retired obligation is immutable');
select throws_ok($$delete from public.service_obligations where code='monthly_review'$$,'55000','SERVICE_OBLIGATION_DELETE_FORBIDDEN','Obligation cannot be deleted');
select throws_ok($$update public.service_obligation_events set event_type='retired' where id=(select id from public.service_obligation_events limit 1)$$,'55000','SERVICE_OBLIGATION_EVIDENCE_IMMUTABLE','event update rejected');
select throws_ok($$delete from public.service_obligation_operations where operation_id='f3700000-0000-4000-8000-000000000001'$$,'55000','SERVICE_OBLIGATION_EVIDENCE_IMMUTABLE','operation delete rejected');

-- Invalid Organization timezone is stable and failed commands consume nothing.
update public.organizations set timezone='Not/A_Timezone' where id='f3200000-0000-4000-8000-000000000001';
set local role authenticated;
set local "request.jwt.claim.sub"='f3100000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.get_service_obligations('f3200000-0000-4000-8000-000000000001','f3600000-0000-4000-8000-000000000001','all',100)$$,'22023','ORGANIZATION_TIMEZONE_INVALID','read never falls back to UTC');
select throws_ok($$select * from public.activate_service_obligation('f3200000-0000-4000-8000-000000000001',public.g3a_test_obligation_id('timezone_draft'),'f3700000-0000-4000-8000-000000000022')$$,'22023','ORGANIZATION_TIMEZONE_INVALID','activation never falls back to UTC');
reset role;
select is((select count(*) from public.service_obligation_operations where operation_id='f3700000-0000-4000-8000-000000000022'),0::bigint,'failed timezone command consumes no UUID');
update public.organizations set timezone='Pacific/Kiritimati' where id='f3200000-0000-4000-8000-000000000001';
set local role authenticated;
set local "request.jwt.claim.sub"='f3100000-0000-4000-8000-000000000001';
select lives_ok($$select * from public.activate_service_obligation('f3200000-0000-4000-8000-000000000001',public.g3a_test_obligation_id('timezone_draft'),'f3700000-0000-4000-8000-000000000022')$$,'failed timezone UUID is reusable after repair');
reset role;
select ok(pg_catalog.strpos((
  select pg_catalog.pg_get_constraintdef(constraint_row.oid)
  from pg_catalog.pg_constraint as constraint_row
  where constraint_row.conrelid = 'public.tasks'::regclass
    and constraint_row.conname = 'tasks_related_entity_pair_check'
),'service_obligation') > 0,'G3C Task relation taxonomy includes Service Obligation');

select * from finish();
rollback;

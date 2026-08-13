begin;
create extension if not exists pgtap;
select no_plan();

-- Exact persistence, lineage, indexing, and closed security boundary.
select has_table('public','service_obligation_occurrences','occurrence table exists');
select columns_are('public','service_obligation_occurrences',array[
  'id','organization_id','service_obligation_id','client_service_id',
  'scheduled_on','status','obligation_code_snapshot',
  'obligation_title_snapshot','schedule_type_snapshot','anchor_on_snapshot',
  'satisfied_at','waived_at','created_at','updated_at'
],'occurrence schema is exact');
select col_default_is('public','service_obligation_occurrences','status','open','occurrences default open');
select fk_ok('public','service_obligation_occurrences',array['organization_id','service_obligation_id'],'public','service_obligations',array['organization_id','id'],'obligation lineage is tenant-safe');
select fk_ok('public','service_obligation_occurrences',array['organization_id','client_service_id'],'public','client_services',array['organization_id','id'],'Client Service lineage is tenant-safe');
select has_index('public','service_obligation_occurrences','service_obligation_occurrences_schedule_key','scheduled identity is unique');
select has_index('public','service_obligation_occurrences','service_obligation_occurrences_status_read_idx','scope reads are indexed');
select has_index('public','service_obligation_occurrences','service_obligation_occurrences_open_read_idx','open chronology is indexed');
select has_index('public','service_obligation_occurrences','service_obligation_occurrences_terminal_read_idx','terminal chronology is indexed');
select has_trigger('public','service_obligation_occurrences','service_obligation_occurrences_validate_mutation','occurrence terminality is guarded');
select has_trigger('public','service_obligation_occurrences','service_obligation_occurrences_set_updated_at','occurrence updates are timestamped');
select hasnt_column('public','service_obligation_occurrences','assignee_membership_id','occurrences have no assignee');
select hasnt_column('public','service_obligation_occurrences','task_id','occurrences have no Task');
select hasnt_column('public','service_obligation_occurrences','price','occurrences have no price');
select hasnt_column('public','service_obligation_occurrences','external_id','occurrences have no external identifier');

select has_table('public','service_occurrence_resolution_evidence','resolution evidence exists');
select columns_are('public','service_occurrence_resolution_evidence',array[
  'id','organization_id','occurrence_id','actor_membership_id',
  'resolution_type','summary','created_at'
],'resolution evidence schema is exact');
select fk_ok('public','service_occurrence_resolution_evidence',array['organization_id','occurrence_id'],'public','service_obligation_occurrences',array['organization_id','id'],'evidence occurrence lineage is tenant-safe');
select fk_ok('public','service_occurrence_resolution_evidence',array['organization_id','actor_membership_id'],'public','organization_memberships',array['organization_id','id'],'evidence actor lineage is tenant-safe');
select has_index('public','service_occurrence_resolution_evidence','service_occurrence_resolution_occurrence_key','one terminal evidence row is enforced');
select has_trigger('public','service_occurrence_resolution_evidence','service_occurrence_resolution_evidence_reject_mutation','resolution evidence is immutable');

select has_table('public','service_occurrence_operations','operation evidence exists');
select columns_are('public','service_occurrence_operations',array[
  'organization_id','operation_id','service_obligation_id','occurrence_id',
  'command_type','request_fingerprint_sha256_checksum','result_snapshot',
  'created_at'
],'operation schema is exact');
select has_index('public','service_occurrence_operations','service_occurrence_operations_pkey','operation UUID is tenant replay key');
select has_index('public','service_occurrence_operations','service_occurrence_operations_chronology_idx','operation chronology is indexed');
select has_trigger('public','service_occurrence_operations','service_occurrence_operations_reject_mutation','operation evidence is immutable');
select has_table('public','service_occurrence_operation_results','materialization lineage exists');
select fk_ok('public','service_occurrence_operation_results',array['organization_id','operation_id'],'public','service_occurrence_operations',array['organization_id','operation_id'],'result operation lineage is tenant-safe');
select fk_ok('public','service_occurrence_operation_results',array['organization_id','occurrence_id'],'public','service_obligation_occurrences',array['organization_id','id'],'result occurrence lineage is tenant-safe');
select has_trigger('public','service_occurrence_operation_results','service_occurrence_operation_results_reject_mutation','result lineage is immutable');

select ok((select relrowsecurity from pg_catalog.pg_class where oid=('public.'||table_name)::regclass),table_name||' has RLS enabled')
from (values ('service_obligation_occurrences'),('service_occurrence_resolution_evidence'),('service_occurrence_operations'),('service_occurrence_operation_results')) tables(table_name);
select policies_are('public',table_name,array[]::text[],table_name||' has zero policies')
from (values ('service_obligation_occurrences'),('service_occurrence_resolution_evidence'),('service_occurrence_operations'),('service_occurrence_operation_results')) tables(table_name);
select table_privs_are('public',table_name,role_name,array[]::text[],role_name||' has zero privileges on '||table_name)
from (values ('service_obligation_occurrences'),('service_occurrence_resolution_evidence'),('service_occurrence_operations'),('service_occurrence_operation_results')) tables(table_name)
cross join (values ('anon'),('authenticated'),('service_role')) roles(role_name);
select is((select pg_catalog.pg_get_userbyid(relowner) from pg_catalog.pg_class where oid=('public.'||table_name)::regclass),'postgres',table_name||' is postgres-owned')
from (values ('service_obligation_occurrences'),('service_occurrence_resolution_evidence'),('service_occurrence_operations'),('service_occurrence_operation_results')) tables(table_name);

select has_function('public','materialize_service_obligation_occurrences',array['uuid','uuid','uuid','integer'],'materialize RPC exists');
select has_function('public','satisfy_service_obligation_occurrence',array['uuid','uuid','uuid','text'],'satisfy RPC exists');
select has_function('public','waive_service_obligation_occurrence',array['uuid','uuid','uuid','text'],'waive RPC exists');
select has_function('public','get_service_obligation_occurrences',array['uuid','uuid','text','integer'],'read RPC exists');
select is(pg_catalog.pg_get_function_result('public.materialize_service_obligation_occurrences(uuid,uuid,uuid,integer)'::regprocedure),'TABLE(created_occurrence_ids uuid[], created_count integer, has_more boolean, replayed boolean)','materialize DTO is exact');
select is(pg_catalog.pg_get_function_result('public.get_service_obligation_occurrences(uuid,uuid,text,integer)'::regprocedure),'TABLE(service_obligation_occurrence_id uuid, obligation_code text, obligation_title text, scheduled_on date, status text, is_overdue boolean, satisfied_at timestamp with time zone, waived_at timestamp with time zone, resolution_summary text, created_at timestamp with time zone, can_satisfy boolean, can_waive boolean, has_active_task_handoff boolean, active_handoff_task_id uuid, active_handoff_task_status text, active_handoff_task_title text, active_handoff_assignee_display_name text)','read DTO is bounded and exact');
select function_privs_are('public',function_name,arg_types,'authenticated',array['EXECUTE'],function_name||' is authenticated callable')
from (values
 ('materialize_service_obligation_occurrences',array['uuid','uuid','uuid','integer']::text[]),
 ('satisfy_service_obligation_occurrence',array['uuid','uuid','uuid','text']::text[]),
 ('waive_service_obligation_occurrence',array['uuid','uuid','uuid','text']::text[]),
 ('get_service_obligation_occurrences',array['uuid','uuid','text','integer']::text[])
) functions(function_name,arg_types);
select function_privs_are('public',function_name,arg_types,'service_role',array[]::text[],function_name||' gives service_role no authority')
from (values
 ('materialize_service_obligation_occurrences',array['uuid','uuid','uuid','integer']::text[]),
 ('satisfy_service_obligation_occurrence',array['uuid','uuid','uuid','text']::text[]),
 ('waive_service_obligation_occurrence',array['uuid','uuid','uuid','text']::text[]),
 ('get_service_obligation_occurrences',array['uuid','uuid','text','integer']::text[])
) functions(function_name,arg_types);
select is((select prosecdef from pg_catalog.pg_proc where oid=function_name::regprocedure),true,function_name||' is SECURITY DEFINER')
from (values
 ('public.materialize_service_obligation_occurrences(uuid,uuid,uuid,integer)'),
 ('public.satisfy_service_obligation_occurrence(uuid,uuid,uuid,text)'),
 ('public.waive_service_obligation_occurrence(uuid,uuid,uuid,text)'),
 ('public.get_service_obligation_occurrences(uuid,uuid,text,integer)')
) functions(function_name);
select is((select proconfig from pg_catalog.pg_proc where oid=function_name::regprocedure),array['search_path=""']::text[],function_name||' has empty search path')
from (values
 ('public.materialize_service_obligation_occurrences(uuid,uuid,uuid,integer)'),
 ('public.satisfy_service_obligation_occurrence(uuid,uuid,uuid,text)'),
 ('public.waive_service_obligation_occurrence(uuid,uuid,uuid,text)'),
 ('public.get_service_obligation_occurrences(uuid,uuid,text,integer)')
) functions(function_name);
select is((select count(*)::integer from pg_catalog.pg_proc where pronamespace='public'::regnamespace and proname=function_name),1,function_name||' has one overload')
from (values ('materialize_service_obligation_occurrences'),('satisfy_service_obligation_occurrence'),('waive_service_obligation_occurrence'),('get_service_obligation_occurrences')) functions(function_name);
select policies_are('storage','objects',array['artwork_asset_intakes_exact_insert'],'Storage policy inventory remains unchanged');

-- Fixtures use explicit immutable lifecycle evidence so historical-window
-- behavior is independent of the wall-clock time at which this test runs.
set local timezone='America/New_York';
insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at) values
 ('fa100000-0000-4000-8000-000000000001','owner-g3b@example.com','x','{}',now(),now()),
 ('fa100000-0000-4000-8000-000000000002','admin-g3b@example.com','x','{}',now(),now()),
 ('fa100000-0000-4000-8000-000000000003','manager-g3b@example.com','x','{}',now(),now()),
 ('fa100000-0000-4000-8000-000000000004','sales-g3b@example.com','x','{}',now(),now()),
 ('fa100000-0000-4000-8000-000000000005','finance-g3b@example.com','x','{}',now(),now()),
 ('fa100000-0000-4000-8000-000000000006','designer-g3b@example.com','x','{}',now(),now()),
 ('fa100000-0000-4000-8000-000000000007','external-g3b@example.com','x','{}',now(),now());
insert into public.organizations(id,name,timezone) values
 ('fa200000-0000-4000-8000-000000000001','G3B','America/New_York');
insert into public.organization_memberships(id,organization_id,user_id,role,status) values
 ('fa300000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000001','fa100000-0000-4000-8000-000000000001','owner','active'),
 ('fa300000-0000-4000-8000-000000000002','fa200000-0000-4000-8000-000000000001','fa100000-0000-4000-8000-000000000002','administrator','active'),
 ('fa300000-0000-4000-8000-000000000003','fa200000-0000-4000-8000-000000000001','fa100000-0000-4000-8000-000000000003','sales_manager','active'),
 ('fa300000-0000-4000-8000-000000000004','fa200000-0000-4000-8000-000000000001','fa100000-0000-4000-8000-000000000004','salesperson','active'),
 ('fa300000-0000-4000-8000-000000000005','fa200000-0000-4000-8000-000000000001','fa100000-0000-4000-8000-000000000005','finance','active'),
 ('fa300000-0000-4000-8000-000000000006','fa200000-0000-4000-8000-000000000001','fa100000-0000-4000-8000-000000000006','designer','active'),
 ('fa300000-0000-4000-8000-000000000007','fa200000-0000-4000-8000-000000000001','fa100000-0000-4000-8000-000000000007','advertiser','active');
insert into public.profiles(id,display_name,normalized_email,active_organization_id,status) values
 ('fa100000-0000-4000-8000-000000000001','G3B Owner','owner-g3b@example.com','fa200000-0000-4000-8000-000000000001','active'),
 ('fa100000-0000-4000-8000-000000000002','G3B Admin','admin-g3b@example.com','fa200000-0000-4000-8000-000000000001','active'),
 ('fa100000-0000-4000-8000-000000000003','G3B Manager','manager-g3b@example.com','fa200000-0000-4000-8000-000000000001','active'),
 ('fa100000-0000-4000-8000-000000000004','G3B Sales','sales-g3b@example.com','fa200000-0000-4000-8000-000000000001','active'),
 ('fa100000-0000-4000-8000-000000000005','G3B Finance','finance-g3b@example.com','fa200000-0000-4000-8000-000000000001','active'),
 ('fa100000-0000-4000-8000-000000000006','G3B Designer','designer-g3b@example.com','fa200000-0000-4000-8000-000000000001','active'),
 ('fa100000-0000-4000-8000-000000000007','G3B External','external-g3b@example.com','fa200000-0000-4000-8000-000000000001','active')
on conflict(id) do update set active_organization_id=excluded.active_organization_id,status=excluded.status;
insert into public.service_definitions(id,organization_id,code,name,status) values
 ('fa500000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000001','g3b_service','G3B Service','active');
insert into public.clients(id,organization_id,name,normalized_name,status,primary_account_owner_membership_id) values
 ('fa400000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000001','G3B Main','g3b main','active','fa300000-0000-4000-8000-000000000004'),
 ('fa400000-0000-4000-8000-000000000002','fa200000-0000-4000-8000-000000000001','G3B Paused','g3b paused','active',null),
 ('fa400000-0000-4000-8000-000000000003','fa200000-0000-4000-8000-000000000001','G3B Partial','g3b partial','active',null),
 ('fa400000-0000-4000-8000-000000000004','fa200000-0000-4000-8000-000000000001','G3B Long History','g3b long history','active',null),
 ('fa400000-0000-4000-8000-000000000005','fa200000-0000-4000-8000-000000000001','G3B Ended History','g3b ended history','active',null);
insert into public.client_services(id,organization_id,client_id,service_definition_id,status,primary_owner_membership_id,started_on,ended_on) values
 ('fa600000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000001','fa400000-0000-4000-8000-000000000001','fa500000-0000-4000-8000-000000000001','active','fa300000-0000-4000-8000-000000000001',current_date-20,null),
 ('fa600000-0000-4000-8000-000000000002','fa200000-0000-4000-8000-000000000001','fa400000-0000-4000-8000-000000000002','fa500000-0000-4000-8000-000000000001','active','fa300000-0000-4000-8000-000000000001',current_date-20,null),
 ('fa600000-0000-4000-8000-000000000003','fa200000-0000-4000-8000-000000000001','fa400000-0000-4000-8000-000000000003','fa500000-0000-4000-8000-000000000001','active','fa300000-0000-4000-8000-000000000001',current_date-20,null),
 ('fa600000-0000-4000-8000-000000000004','fa200000-0000-4000-8000-000000000001','fa400000-0000-4000-8000-000000000004','fa500000-0000-4000-8000-000000000001','active','fa300000-0000-4000-8000-000000000001',current_date-2200,null),
 ('fa600000-0000-4000-8000-000000000005','fa200000-0000-4000-8000-000000000001','fa400000-0000-4000-8000-000000000005','fa500000-0000-4000-8000-000000000001','ended','fa300000-0000-4000-8000-000000000001','2024-01-01','2024-06-01');
insert into public.service_obligations(id,organization_id,client_service_id,code,title,status,schedule_type,anchor_on) values
 ('fa700000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000001','fa600000-0000-4000-8000-000000000001','weekly_main','Weekly Main','active','weekly',current_date-14),
 ('fa700000-0000-4000-8000-000000000002','fa200000-0000-4000-8000-000000000001','fa600000-0000-4000-8000-000000000002','paused_once','Paused Once','active','one_time',current_date-7),
 ('fa700000-0000-4000-8000-000000000003','fa200000-0000-4000-8000-000000000001','fa600000-0000-4000-8000-000000000003','partial_once','Partial Once','active','one_time',current_date-5),
 ('fa700000-0000-4000-8000-000000000004','fa200000-0000-4000-8000-000000000001','fa600000-0000-4000-8000-000000000001','preactivation','Preactivation','active','one_time',current_date-15),
 ('fa700000-0000-4000-8000-000000000005','fa200000-0000-4000-8000-000000000001','fa600000-0000-4000-8000-000000000001','future_once','Future Once','active','one_time',current_date+1),
 ('fa700000-0000-4000-8000-000000000006','fa200000-0000-4000-8000-000000000001','fa600000-0000-4000-8000-000000000004','long_weekly','Long Weekly','active','weekly',current_date-2100),
 ('fa700000-0000-4000-8000-000000000007','fa200000-0000-4000-8000-000000000001','fa600000-0000-4000-8000-000000000005','retired_monthly','Retired Monthly','retired','monthly','2024-01-31'),
 ('fa700000-0000-4000-8000-000000000008','fa200000-0000-4000-8000-000000000001','fa600000-0000-4000-8000-000000000005','ended_monthly','Ended Monthly','active','monthly','2024-01-31');
insert into public.client_service_events(id,organization_id,client_service_id,actor_membership_id,event_type,new_values,created_at) values
 ('fab00000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000001','fa600000-0000-4000-8000-000000000001','fa300000-0000-4000-8000-000000000001','activated','{"status":"active"}',(current_date-20)::timestamp at time zone 'America/New_York'),
 ('fab00000-0000-4000-8000-000000000002','fa200000-0000-4000-8000-000000000001','fa600000-0000-4000-8000-000000000002','fa300000-0000-4000-8000-000000000001','activated','{"status":"active"}',(current_date-20)::timestamp at time zone 'America/New_York'),
 ('fab00000-0000-4000-8000-000000000003','fa200000-0000-4000-8000-000000000001','fa600000-0000-4000-8000-000000000002','fa300000-0000-4000-8000-000000000001','paused','{"status":"paused"}',(current_date-7)::timestamp at time zone 'America/New_York'),
 ('fab00000-0000-4000-8000-000000000004','fa200000-0000-4000-8000-000000000001','fa600000-0000-4000-8000-000000000002','fa300000-0000-4000-8000-000000000001','resumed','{"status":"active"}',(current_date-6)::timestamp at time zone 'America/New_York'),
 ('fab00000-0000-4000-8000-000000000005','fa200000-0000-4000-8000-000000000001','fa600000-0000-4000-8000-000000000003','fa300000-0000-4000-8000-000000000001','activated','{"status":"active"}',(current_date-20)::timestamp at time zone 'America/New_York'),
 ('fab00000-0000-4000-8000-000000000006','fa200000-0000-4000-8000-000000000001','fa600000-0000-4000-8000-000000000003','fa300000-0000-4000-8000-000000000001','paused','{"status":"paused"}',((current_date-5)::timestamp + interval '12 hours') at time zone 'America/New_York'),
 ('fab00000-0000-4000-8000-000000000007','fa200000-0000-4000-8000-000000000001','fa600000-0000-4000-8000-000000000003','fa300000-0000-4000-8000-000000000001','resumed','{"status":"active"}',(current_date-4)::timestamp at time zone 'America/New_York'),
 ('fab00000-0000-4000-8000-000000000008','fa200000-0000-4000-8000-000000000001','fa600000-0000-4000-8000-000000000004','fa300000-0000-4000-8000-000000000001','activated','{"status":"active"}',(current_date-2200)::timestamp at time zone 'America/New_York'),
 ('fab00000-0000-4000-8000-000000000009','fa200000-0000-4000-8000-000000000001','fa600000-0000-4000-8000-000000000005','fa300000-0000-4000-8000-000000000001','activated','{"status":"active"}','2024-01-01 00:00'::timestamp at time zone 'America/New_York'),
 ('fab00000-0000-4000-8000-000000000010','fa200000-0000-4000-8000-000000000001','fa600000-0000-4000-8000-000000000005','fa300000-0000-4000-8000-000000000001','ended','{"status":"ended"}','2024-06-01 00:00'::timestamp at time zone 'America/New_York');
insert into public.service_obligation_events(id,organization_id,service_obligation_id,actor_membership_id,event_type,new_values,created_at)
select id,'fa200000-0000-4000-8000-000000000001',obligation_id,'fa300000-0000-4000-8000-000000000001','activated','{"status":"active"}',activated_at
from (values
 ('fac00000-0000-4000-8000-000000000001'::uuid,'fa700000-0000-4000-8000-000000000001'::uuid,(current_date-10)::timestamp at time zone 'America/New_York'),
 ('fac00000-0000-4000-8000-000000000002','fa700000-0000-4000-8000-000000000002',(current_date-10)::timestamp at time zone 'America/New_York'),
 ('fac00000-0000-4000-8000-000000000003','fa700000-0000-4000-8000-000000000003',(current_date-10)::timestamp at time zone 'America/New_York'),
 ('fac00000-0000-4000-8000-000000000004','fa700000-0000-4000-8000-000000000004',(current_date-10)::timestamp at time zone 'America/New_York'),
 ('fac00000-0000-4000-8000-000000000005','fa700000-0000-4000-8000-000000000005',(current_date-10)::timestamp at time zone 'America/New_York'),
 ('fac00000-0000-4000-8000-000000000006','fa700000-0000-4000-8000-000000000006',(current_date-2200)::timestamp at time zone 'America/New_York'),
 ('fac00000-0000-4000-8000-000000000007','fa700000-0000-4000-8000-000000000007','2024-01-01 00:00'::timestamp at time zone 'America/New_York'),
 ('fac00000-0000-4000-8000-000000000008','fa700000-0000-4000-8000-000000000008','2024-01-01 00:00'::timestamp at time zone 'America/New_York')
) fixture(id,obligation_id,activated_at);
insert into public.service_obligation_events(id,organization_id,service_obligation_id,actor_membership_id,event_type,new_values,created_at) values
 ('fac00000-0000-4000-8000-000000000009','fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000007','fa300000-0000-4000-8000-000000000001','retired','{"status":"retired"}','2024-05-01 00:00'::timestamp at time zone 'America/New_York');

-- Trusted boundary plus test-only inspection after zero-privilege assertions.
grant select on public.service_obligation_occurrences,
  public.service_occurrence_resolution_evidence,
  public.service_occurrence_operations,
  public.service_occurrence_operation_results to authenticated;
create function public.g3b_test_occurrence_id(p_latest boolean)
returns uuid language sql stable security definer set search_path = '' as $$
  select occurrence.id
  from public.service_obligation_occurrences as occurrence
  where occurrence.organization_id = 'fa200000-0000-4000-8000-000000000001'
    and occurrence.service_obligation_id = 'fa700000-0000-4000-8000-000000000001'
  order by
    case when p_latest then occurrence.scheduled_on end desc,
    occurrence.scheduled_on
  limit 1
$$;
grant execute on function public.g3b_test_occurrence_id(boolean)
to authenticated;

set local role authenticated;
set local "request.jwt.claim.sub"='fa100000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.materialize_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000001','fad00000-0000-4000-8000-000000000000',0)$$,'22023','SERVICE_OCCURRENCE_INVALID_INPUT','limit zero rejected');
select throws_ok($$select * from public.materialize_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000001','fad00000-0000-4000-8000-000000000000',201)$$,'22023','SERVICE_OCCURRENCE_INVALID_INPUT','limit above 200 rejected');
select is((select created_count from public.materialize_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000001','fad00000-0000-4000-8000-000000000001',1)),1,'limit one creates one occurrence');
select ok((select has_more from public.materialize_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000001','fad00000-0000-4000-8000-000000000001',1)),'exact replay preserves has_more');
select ok((select replayed from public.materialize_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000001','fad00000-0000-4000-8000-000000000001',1)),'materialization replay is explicit');
select throws_ok($$select * from public.materialize_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000001','fad00000-0000-4000-8000-000000000001',2)$$,'55000','SERVICE_OCCURRENCE_OPERATION_CONFLICT','changed materialization request conflicts');
select is((select created_count from public.materialize_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000001','fad00000-0000-4000-8000-000000000002',100)),1,'second batch recovers remaining due date');
reset role;
select is((select count(*) from public.service_obligation_occurrences where service_obligation_id='fa700000-0000-4000-8000-000000000001'),2::bigint,'weekly materialization has exact dates without duplicates');
select is((select count(*) from public.service_occurrence_operation_results where operation_id='fad00000-0000-4000-8000-000000000001'),1::bigint,'materialization result lineage is exact');
set local role authenticated;
set local "request.jwt.claim.sub"='fa100000-0000-4000-8000-000000000001';

select is((select created_count from public.materialize_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000002','fad00000-0000-4000-8000-000000000003',100)),0,'fully paused scheduled day is permanently suppressed');
select is((select created_count from public.materialize_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000002','fad00000-0000-4000-8000-000000000004',100)),0,'later command does not backfill paused day');
select is((select created_count from public.materialize_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000003','fad00000-0000-4000-8000-000000000005',100)),1,'morning-active scheduled day is eligible');
select is((select created_count from public.materialize_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000004','fad00000-0000-4000-8000-000000000006',100)),0,'pre-activation date is permanently suppressed');
select is((select created_count from public.materialize_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000005','fad00000-0000-4000-8000-000000000007',100)),0,'future scheduled date is not persisted');
select is((select created_count from public.materialize_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000006','fad00000-0000-4000-8000-000000000008',100)),100,'limit 100 creates exactly 100');
select ok((select has_more from public.materialize_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000006','fad00000-0000-4000-8000-000000000008',100)),'limit 100 reports more');
select is((select created_count from public.materialize_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000006','fad00000-0000-4000-8000-000000000009',200)),200,'limit 200 creates exactly 200');
select ok((select has_more from public.materialize_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000006','fad00000-0000-4000-8000-000000000009',200)),'limit 200 authoritatively reports final missing date');
select is((select created_count from public.materialize_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000006','fad00000-0000-4000-8000-000000000010',100)),1,'final batch recovers the last eligible date');
select ok(not (select has_more from public.materialize_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000006','fad00000-0000-4000-8000-000000000010',100)),'final batch reports no more');
select is((select created_count from public.materialize_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000007','fad00000-0000-4000-8000-000000000011',100)),4,'retired monthly materialization preserves four eligible dates only');
select is((select created_count from public.materialize_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000008','fad00000-0000-4000-8000-000000000012',100)),5,'ended parent preserves five pre-end monthly dates only');
reset role;
select ok(not exists(select 1 from public.service_obligation_occurrences where scheduled_on > (now() at time zone 'America/New_York')::date),'no future occurrence exists');
select results_eq($$select scheduled_on::text from public.service_obligation_occurrences where service_obligation_id='fa700000-0000-4000-8000-000000000007' order by scheduled_on$$,$$values ('2024-01-31'),('2024-02-29'),('2024-03-31'),('2024-04-30')$$,'monthly materialization clamps leap February and returns to anchor day without drift');
select ok(not exists(select 1 from public.service_obligation_occurrences where service_obligation_id='fa700000-0000-4000-8000-000000000007' and scheduled_on>='2024-05-01'),'post-retirement dates are suppressed');
select ok(not exists(select 1 from public.service_obligation_occurrences where service_obligation_id='fa700000-0000-4000-8000-000000000008' and scheduled_on>='2024-06-01'),'post-end dates are suppressed');
set local role authenticated;
set local "request.jwt.claim.sub"='fa100000-0000-4000-8000-000000000001';

select is((select count(*) from public.get_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000001','open',100)),2::bigint,'Owner reads open scope');
select ok((select bool_and(can_satisfy and can_waive) from public.get_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000001','open',100)),'Owner can resolve open occurrences');
select ok((select bool_and(is_overdue = (scheduled_on < (now() at time zone 'America/New_York')::date)) from public.get_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000001','open',100)),'overdue is derived from local today and excludes today');

select lives_ok($$select * from public.satisfy_service_obligation_occurrence('fa200000-0000-4000-8000-000000000001',public.g3b_test_occurrence_id(false),'fae00000-0000-4000-8000-000000000001','  Completed manually.  ')$$,'Owner manually satisfies open occurrence');
select is((select status from public.satisfy_service_obligation_occurrence('fa200000-0000-4000-8000-000000000001',public.g3b_test_occurrence_id(false),'fae00000-0000-4000-8000-000000000001','  Completed manually.  ')),'satisfied','exact satisfy replay returns terminal result');
select ok((select replayed from public.satisfy_service_obligation_occurrence('fa200000-0000-4000-8000-000000000001',public.g3b_test_occurrence_id(false),'fae00000-0000-4000-8000-000000000001','  Completed manually.  ')),'satisfy replay is explicit');
select lives_ok($$select * from public.waive_service_obligation_occurrence('fa200000-0000-4000-8000-000000000001',public.g3b_test_occurrence_id(true),'fae00000-0000-4000-8000-000000000002','  Intentionally excused.  ')$$,'Owner waives the specific occurrence');
reset role;
select results_eq($$select status,satisfied_at is not null,waived_at is not null from public.service_obligation_occurrences where service_obligation_id='fa700000-0000-4000-8000-000000000001' order by status$$,$$values ('satisfied'::text,true,false),('waived'::text,false,true)$$,'terminal timestamps exactly match status');
select is((select count(*) from public.service_occurrence_resolution_evidence where occurrence_id in (select id from public.service_obligation_occurrences where service_obligation_id='fa700000-0000-4000-8000-000000000001')),2::bigint,'each resolution has exactly one evidence row');
select results_eq($$select resolution_type,summary from public.service_occurrence_resolution_evidence where occurrence_id in (select id from public.service_obligation_occurrences where service_obligation_id='fa700000-0000-4000-8000-000000000001') order by resolution_type$$,$$values ('manual_completion'::text,'Completed manually.'::text),('waiver'::text,'Intentionally excused.'::text)$$,'evidence taxonomy and canonical summaries are exact');
set local role authenticated;
set local "request.jwt.claim.sub"='fa100000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.waive_service_obligation_occurrence('fa200000-0000-4000-8000-000000000001',public.g3b_test_occurrence_id(false),'fae00000-0000-4000-8000-000000000003','Cannot change')$$,'55000','SERVICE_OCCURRENCE_INVALID_STATE','satisfied is terminal');
select throws_ok($$select * from public.satisfy_service_obligation_occurrence('fa200000-0000-4000-8000-000000000001',public.g3b_test_occurrence_id(true),'fae00000-0000-4000-8000-000000000004','Cannot change')$$,'55000','SERVICE_OCCURRENCE_INVALID_STATE','waived is terminal');
select throws_ok($$select * from public.satisfy_service_obligation_occurrence('fa200000-0000-4000-8000-000000000001',public.g3b_test_occurrence_id(false),'fae00000-0000-4000-8000-000000000005','  ')$$,'22023','SERVICE_OCCURRENCE_INVALID_INPUT','blank completion summary rejected');

set local "request.jwt.claim.sub"='fa100000-0000-4000-8000-000000000002';
select is((select count(*) from public.get_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000001','all',100)),2::bigint,'Administrator sees all occurrences');
set local "request.jwt.claim.sub"='fa100000-0000-4000-8000-000000000003';
select ok((select bool_and(not can_satisfy and not can_waive) from public.get_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000001','all',100)),'Sales Manager reads without resolution capability');
select throws_ok($$select * from public.materialize_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000001','faf00000-0000-4000-8000-000000000001',100)$$,'42501','NOT_AUTHORIZED','Sales Manager cannot materialize');
set local "request.jwt.claim.sub"='fa100000-0000-4000-8000-000000000004';
select ok((select bool_and(resolution_summary is null and not can_satisfy and not can_waive) from public.get_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000001','all',100)),'account-owning Salesperson receives coarsened read');
select is((select count(*) from public.get_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000003','all',100)),0::bigint,'Salesperson cannot read unowned Client occurrence');
set local "request.jwt.claim.sub"='fa100000-0000-4000-8000-000000000005';
select throws_ok($$select * from public.get_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000001','all',100)$$,'42501','NOT_AUTHORIZED','Finance has no generic read');
set local "request.jwt.claim.sub"='fa100000-0000-4000-8000-000000000006';
select throws_ok($$select * from public.get_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000001','all',100)$$,'42501','NOT_AUTHORIZED','Designer has no generic read');
set local "request.jwt.claim.sub"='fa100000-0000-4000-8000-000000000007';
select throws_ok($$select * from public.get_service_obligation_occurrences('fa200000-0000-4000-8000-000000000001','fa700000-0000-4000-8000-000000000001','all',100)$$,'42501','NOT_AUTHORIZED','external role is denied');

reset role;
select throws_ok($$update public.service_obligation_occurrences set obligation_title_snapshot='Changed' where id=(select id from public.service_obligation_occurrences where service_obligation_id='fa700000-0000-4000-8000-000000000001' limit 1)$$,'55000','SERVICE_OCCURRENCE_IMMUTABLE_FIELD','occurrence snapshots never change');
-- Direct mutation probes prove terminal evidence remains immutable.
select throws_ok($$delete from public.service_obligation_occurrences where service_obligation_id='fa700000-0000-4000-8000-000000000001'$$,'55000','SERVICE_OCCURRENCE_DELETE_FORBIDDEN','occurrences cannot be deleted');
select throws_ok($$update public.service_occurrence_resolution_evidence set summary='Changed'$$,'55000','SERVICE_OCCURRENCE_EVIDENCE_IMMUTABLE','resolution evidence cannot change');
select throws_ok($$delete from public.service_occurrence_operations where organization_id='fa200000-0000-4000-8000-000000000001'$$,'55000','SERVICE_OCCURRENCE_EVIDENCE_IMMUTABLE','operation evidence cannot be deleted');
select throws_ok($$update public.service_occurrence_operation_results set result_ordinal=2$$,'55000','SERVICE_OCCURRENCE_EVIDENCE_IMMUTABLE','operation lineage cannot change');
select ok(pg_catalog.strpos((select pg_catalog.pg_get_constraintdef(oid) from pg_catalog.pg_constraint where conrelid='public.tasks'::regclass and conname='tasks_related_entity_pair_check'),'service_obligation_occurrence')>0,'G3C Task relation taxonomy includes Occurrences');

select * from finish();
rollback;

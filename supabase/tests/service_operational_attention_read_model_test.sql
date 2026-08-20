begin;
create extension if not exists pgtap;
select no_plan();
set local timezone = 'UTC';

select has_function(
  'public', 'get_service_operational_attention', array['uuid','integer'],
  'G5A Service Operational Attention read RPC exists'
);
select has_function(
  'public', 'get_command_center_service_attention', array['uuid','integer'],
  'Command Center Service attention wrapper exists'
);
select is(
  pg_catalog.pg_get_function_result(
    'public.get_command_center_service_attention(uuid,integer)'::regprocedure
  ),
  'TABLE(attention_key text, correlation_key text, urgency_window text, condition_code text, severity text, queue_scope text, subject_type text, subject_id uuid, client_id uuid, client_service_id uuid, service_obligation_id uuid, display_title text, display_detail text, context_label text, scheduled_on date, days_relative integer, has_active_task_handoff boolean, active_task_handoff_status text, active_task_handoff_title text, active_task_handoff_assignee_display_name text, action_code text, can_act boolean)',
  'Command Center Service attention wrapper returns the exact DTO'
);
select is(
  (
    select pg_catalog.pg_get_userbyid(proowner)
    from pg_catalog.pg_proc
    where oid = 'public.get_command_center_service_attention(uuid,integer)'::regprocedure
  ),
  'postgres',
  'Command Center Service attention wrapper is postgres-owned'
);
select ok(
  (
    select prosecdef and provolatile = 'v'
      and proconfig = array['search_path=""']::text[]
    from pg_catalog.pg_proc
    where oid = 'public.get_command_center_service_attention(uuid,integer)'::regprocedure
  ),
  'Command Center Service attention wrapper is volatile SECURITY DEFINER with an empty search path'
);
select function_privs_are(
  'public', 'get_command_center_service_attention', array['uuid','integer'],
  'authenticated', array['EXECUTE'],
  'authenticated callers retain wrapper execute privilege'
);
select function_privs_are(
  'public', 'get_command_center_service_attention', array['uuid','integer'],
  'anon', array[]::text[], 'anonymous callers have no wrapper privilege'
);
select function_privs_are(
  'public', 'get_command_center_service_attention', array['uuid','integer'],
  'service_role', array[]::text[], 'service role receives no wrapper authority'
);
select is(
  (
    select count(*)
    from pg_catalog.pg_proc as procedure
    join pg_catalog.pg_namespace as namespace
      on namespace.oid = procedure.pronamespace
    where namespace.nspname = 'public'
      and procedure.proname = 'get_service_operational_attention'
  ),
  1::bigint,
  'G5A exposes exactly one RPC overload'
);
select is(
  pg_catalog.pg_get_function_result(
    'public.get_service_operational_attention(uuid,integer)'::regprocedure
  ),
  'TABLE(attention_key text, condition_code text, severity text, queue_scope text, subject_type text, subject_id uuid, client_id uuid, client_service_id uuid, service_obligation_id uuid, display_title text, display_detail text, scheduled_on date, days_relative integer, has_active_task_handoff boolean, active_task_handoff_status text, active_task_handoff_title text, active_task_handoff_assignee_display_name text, action_code text, can_act boolean)',
  'G5A returns the exact bounded DTO'
);
select is(
  (
    select pg_catalog.pg_get_userbyid(proowner)
    from pg_catalog.pg_proc
    where oid = 'public.get_service_operational_attention(uuid,integer)'::regprocedure
  ),
  'postgres',
  'G5A RPC is postgres-owned'
);
select ok(
  (
    select prosecdef and provolatile = 'v'
      and proconfig = array['search_path=""']::text[]
    from pg_catalog.pg_proc
    where oid = 'public.get_service_operational_attention(uuid,integer)'::regprocedure
  ),
  'G5A RPC is volatile SECURITY DEFINER with an empty search path'
);
select function_privs_are(
  'public', 'get_service_operational_attention', array['uuid','integer'],
  'authenticated', array['EXECUTE'],
  'authenticated callers retain the sensitivity-aware compatibility facade'
);
select function_privs_are(
  'public', 'get_service_operational_attention', array['uuid','integer'],
  'public', array[]::text[], 'PUBLIC cannot execute G5A'
);
select function_privs_are(
  'public', 'get_service_operational_attention', array['uuid','integer'],
  'anon', array[]::text[], 'anon cannot execute G5A'
);
select function_privs_are(
  'public', 'get_service_operational_attention', array['uuid','integer'],
  'service_role', array[]::text[], 'service_role is not granted G5A'
);

insert into auth.users(
  id, email, encrypted_password, raw_user_meta_data, created_at, updated_at
) values
 ('b5100000-0000-4000-8000-000000000001','owner-g5a@example.com','x','{}',now(),now()),
 ('b5100000-0000-4000-8000-000000000002','admin-g5a@example.com','x','{}',now(),now()),
 ('b5100000-0000-4000-8000-000000000003','manager-g5a@example.com','x','{}',now(),now()),
 ('b5100000-0000-4000-8000-000000000004','sales-one-g5a@example.com','x','{}',now(),now()),
 ('b5100000-0000-4000-8000-000000000005','sales-two-g5a@example.com','x','{}',now(),now()),
 ('b5100000-0000-4000-8000-000000000006','finance-g5a@example.com','x','{}',now(),now()),
 ('b5100000-0000-4000-8000-000000000007','designer-g5a@example.com','x','{}',now(),now()),
 ('b5100000-0000-4000-8000-000000000008','external-g5a@example.com','x','{}',now(),now()),
 ('b5100000-0000-4000-8000-000000000009','inactive-profile-g5a@example.com','x','{}',now(),now()),
 ('b5100000-0000-4000-8000-000000000010','inactive-member-g5a@example.com','x','{}',now(),now()),
 ('b5100000-0000-4000-8000-000000000011','wrong-selection-g5a@example.com','x','{}',now(),now()),
 ('b5100000-0000-4000-8000-000000000012','other-owner-g5a@example.com','x','{}',now(),now()),
 ('b5100000-0000-4000-8000-000000000013','east-owner-g5a@example.com','x','{}',now(),now()),
 ('b5100000-0000-4000-8000-000000000014','west-owner-g5a@example.com','x','{}',now(),now());

insert into public.organizations(id,name,timezone,timezone_confirmed) values
 ('b5200000-0000-4000-8000-000000000001','G5A Primary','UTC',true),
 ('b5200000-0000-4000-8000-000000000002','G5A Other','America/Chicago',true),
 ('b5200000-0000-4000-8000-000000000003','G5A East','Pacific/Kiritimati',true),
 ('b5200000-0000-4000-8000-000000000004','G5A West','Etc/GMT+12',true);

insert into public.organization_memberships(
  id,organization_id,user_id,role,status
) values
 ('b5300000-0000-4000-8000-000000000001','b5200000-0000-4000-8000-000000000001','b5100000-0000-4000-8000-000000000001','owner','active'),
 ('b5300000-0000-4000-8000-000000000002','b5200000-0000-4000-8000-000000000001','b5100000-0000-4000-8000-000000000002','administrator','active'),
 ('b5300000-0000-4000-8000-000000000003','b5200000-0000-4000-8000-000000000001','b5100000-0000-4000-8000-000000000003','sales_manager','active'),
 ('b5300000-0000-4000-8000-000000000004','b5200000-0000-4000-8000-000000000001','b5100000-0000-4000-8000-000000000004','salesperson','active'),
 ('b5300000-0000-4000-8000-000000000005','b5200000-0000-4000-8000-000000000001','b5100000-0000-4000-8000-000000000005','salesperson','active'),
 ('b5300000-0000-4000-8000-000000000006','b5200000-0000-4000-8000-000000000001','b5100000-0000-4000-8000-000000000006','finance','active'),
 ('b5300000-0000-4000-8000-000000000007','b5200000-0000-4000-8000-000000000001','b5100000-0000-4000-8000-000000000007','designer','active'),
 ('b5300000-0000-4000-8000-000000000008','b5200000-0000-4000-8000-000000000001','b5100000-0000-4000-8000-000000000008','advertiser','active'),
 ('b5300000-0000-4000-8000-000000000009','b5200000-0000-4000-8000-000000000001','b5100000-0000-4000-8000-000000000009','sales_manager','active'),
 ('b5300000-0000-4000-8000-000000000010','b5200000-0000-4000-8000-000000000001','b5100000-0000-4000-8000-000000000010','administrator','archived'),
 ('b5300000-0000-4000-8000-000000000011','b5200000-0000-4000-8000-000000000001','b5100000-0000-4000-8000-000000000011','administrator','active'),
 ('b5300000-0000-4000-8000-000000000012','b5200000-0000-4000-8000-000000000002','b5100000-0000-4000-8000-000000000012','owner','active'),
 ('b5300000-0000-4000-8000-000000000013','b5200000-0000-4000-8000-000000000003','b5100000-0000-4000-8000-000000000013','owner','active'),
 ('b5300000-0000-4000-8000-000000000014','b5200000-0000-4000-8000-000000000004','b5100000-0000-4000-8000-000000000014','owner','active');

insert into public.profiles(
  id,display_name,normalized_email,active_organization_id,status
) values
 ('b5100000-0000-4000-8000-000000000001','G5A Owner','owner-g5a@example.com','b5200000-0000-4000-8000-000000000001','active'),
 ('b5100000-0000-4000-8000-000000000002','G5A Administrator','admin-g5a@example.com','b5200000-0000-4000-8000-000000000001','active'),
 ('b5100000-0000-4000-8000-000000000003','G5A Manager','manager-g5a@example.com','b5200000-0000-4000-8000-000000000001','active'),
 ('b5100000-0000-4000-8000-000000000004','G5A Sales One','sales-one-g5a@example.com','b5200000-0000-4000-8000-000000000001','active'),
 ('b5100000-0000-4000-8000-000000000005','G5A Sales Two','sales-two-g5a@example.com','b5200000-0000-4000-8000-000000000001','active'),
 ('b5100000-0000-4000-8000-000000000006','G5A Finance','finance-g5a@example.com','b5200000-0000-4000-8000-000000000001','active'),
 ('b5100000-0000-4000-8000-000000000007','G5A Designer','designer-g5a@example.com','b5200000-0000-4000-8000-000000000001','active'),
 ('b5100000-0000-4000-8000-000000000008','G5A External','external-g5a@example.com','b5200000-0000-4000-8000-000000000001','active'),
 ('b5100000-0000-4000-8000-000000000009','G5A Inactive Profile','inactive-profile-g5a@example.com','b5200000-0000-4000-8000-000000000001','archived'),
 ('b5100000-0000-4000-8000-000000000010','G5A Inactive Member','inactive-member-g5a@example.com','b5200000-0000-4000-8000-000000000001','active'),
 ('b5100000-0000-4000-8000-000000000011','G5A Wrong Selection','wrong-selection-g5a@example.com','b5200000-0000-4000-8000-000000000002','active'),
 ('b5100000-0000-4000-8000-000000000012','G5A Other Owner','other-owner-g5a@example.com','b5200000-0000-4000-8000-000000000002','active'),
 ('b5100000-0000-4000-8000-000000000013','G5A East Owner','east-owner-g5a@example.com','b5200000-0000-4000-8000-000000000003','active'),
 ('b5100000-0000-4000-8000-000000000014','G5A West Owner','west-owner-g5a@example.com','b5200000-0000-4000-8000-000000000004','active')
on conflict(id) do update set
  display_name=excluded.display_name,
  normalized_email=excluded.normalized_email,
  active_organization_id=excluded.active_organization_id,
  status=excluded.status;

insert into public.clients(
  id,organization_id,name,normalized_name,status,
  primary_account_owner_membership_id
) values
 ('b5400000-0000-4000-8000-000000000001','b5200000-0000-4000-8000-000000000001','G5A Owned Client','g5a owned client','active','b5300000-0000-4000-8000-000000000004'),
 ('b5400000-0000-4000-8000-000000000002','b5200000-0000-4000-8000-000000000001','G5A Other Sales Client','g5a other sales client','active','b5300000-0000-4000-8000-000000000005'),
 ('b5400000-0000-4000-8000-000000000003','b5200000-0000-4000-8000-000000000002','G5A Other Tenant Client','g5a other tenant client','active','b5300000-0000-4000-8000-000000000012'),
 ('b5400000-0000-4000-8000-000000000004','b5200000-0000-4000-8000-000000000003','G5A East Client','g5a east client','active','b5300000-0000-4000-8000-000000000013'),
 ('b5400000-0000-4000-8000-000000000005','b5200000-0000-4000-8000-000000000004','G5A West Client','g5a west client','active','b5300000-0000-4000-8000-000000000014');

insert into public.service_definitions(
  id,organization_id,code,name,status
) values
 ('b5500000-0000-4000-8000-000000000001','b5200000-0000-4000-8000-000000000001','g5a_care','G5A Website Care','active'),
 ('b5500000-0000-4000-8000-000000000002','b5200000-0000-4000-8000-000000000002','g5a_other','G5A Other Care','active'),
 ('b5500000-0000-4000-8000-000000000003','b5200000-0000-4000-8000-000000000003','g5a_east','G5A East Care','active'),
 ('b5500000-0000-4000-8000-000000000004','b5200000-0000-4000-8000-000000000004','g5a_west','G5A West Care','active');

insert into public.client_services(
  id,organization_id,client_id,service_definition_id,status,
  primary_owner_membership_id,started_on,ended_on
) values
 ('b5600000-0000-4000-8000-000000000001','b5200000-0000-4000-8000-000000000001','b5400000-0000-4000-8000-000000000001','b5500000-0000-4000-8000-000000000001','active','b5300000-0000-4000-8000-000000000001',current_date-30,null),
 ('b5600000-0000-4000-8000-000000000002','b5200000-0000-4000-8000-000000000001','b5400000-0000-4000-8000-000000000001','b5500000-0000-4000-8000-000000000001','ended','b5300000-0000-4000-8000-000000000001',current_date-30,current_date-1),
 ('b5600000-0000-4000-8000-000000000003','b5200000-0000-4000-8000-000000000001','b5400000-0000-4000-8000-000000000002','b5500000-0000-4000-8000-000000000001','active','b5300000-0000-4000-8000-000000000002',current_date-30,null),
 ('b5600000-0000-4000-8000-000000000004','b5200000-0000-4000-8000-000000000002','b5400000-0000-4000-8000-000000000003','b5500000-0000-4000-8000-000000000002','active','b5300000-0000-4000-8000-000000000012',current_date-30,null),
 ('b5600000-0000-4000-8000-000000000005','b5200000-0000-4000-8000-000000000003','b5400000-0000-4000-8000-000000000004','b5500000-0000-4000-8000-000000000003','active','b5300000-0000-4000-8000-000000000013',current_date-30,null),
 ('b5600000-0000-4000-8000-000000000006','b5200000-0000-4000-8000-000000000004','b5400000-0000-4000-8000-000000000005','b5500000-0000-4000-8000-000000000004','active','b5300000-0000-4000-8000-000000000014',current_date-30,null);

insert into public.service_obligations(
  id,organization_id,client_service_id,code,title,status,schedule_type,anchor_on
) values
 ('b5700000-0000-4000-8000-000000000001','b5200000-0000-4000-8000-000000000001','b5600000-0000-4000-8000-000000000001','monthly_review','Current Monthly Review','active','weekly',current_date-30),
 ('b5700000-0000-4000-8000-000000000002','b5200000-0000-4000-8000-000000000001','b5600000-0000-4000-8000-000000000002','ended_review','Ended Service Review','active','weekly',current_date-30),
 ('b5700000-0000-4000-8000-000000000003','b5200000-0000-4000-8000-000000000001','b5600000-0000-4000-8000-000000000001','retired_review','Retired Review','retired','weekly',current_date-30),
 ('b5700000-0000-4000-8000-000000000004','b5200000-0000-4000-8000-000000000001','b5600000-0000-4000-8000-000000000003','other_sales_review','Other Sales Review','active','weekly',current_date-30),
 ('b5700000-0000-4000-8000-000000000005','b5200000-0000-4000-8000-000000000002','b5600000-0000-4000-8000-000000000004','other_tenant_review','Other Tenant Review','active','weekly',current_date-30),
 ('b5700000-0000-4000-8000-000000000006','b5200000-0000-4000-8000-000000000003','b5600000-0000-4000-8000-000000000005','east_review','East Review','active','weekly',current_date-30),
 ('b5700000-0000-4000-8000-000000000007','b5200000-0000-4000-8000-000000000004','b5600000-0000-4000-8000-000000000006','west_review','West Review','active','weekly',current_date-30);

insert into public.service_obligation_occurrences(
  id,organization_id,service_obligation_id,client_service_id,scheduled_on,
  status,obligation_code_snapshot,obligation_title_snapshot,
  schedule_type_snapshot,anchor_on_snapshot,satisfied_at,waived_at
) values
 ('b5800000-0000-4000-8000-000000000001','b5200000-0000-4000-8000-000000000001','b5700000-0000-4000-8000-000000000001','b5600000-0000-4000-8000-000000000001',current_date-3,'open','monthly_review','Snapshot Monthly Review','weekly',current_date-30,null,null),
 ('b5800000-0000-4000-8000-000000000002','b5200000-0000-4000-8000-000000000001','b5700000-0000-4000-8000-000000000001','b5600000-0000-4000-8000-000000000001',current_date,'open','monthly_review','Snapshot Monthly Review','weekly',current_date-30,null,null),
 ('b5800000-0000-4000-8000-000000000003','b5200000-0000-4000-8000-000000000001','b5700000-0000-4000-8000-000000000001','b5600000-0000-4000-8000-000000000001',current_date+1,'open','monthly_review','Snapshot Monthly Review','weekly',current_date-30,null,null),
 ('b5800000-0000-4000-8000-000000000004','b5200000-0000-4000-8000-000000000001','b5700000-0000-4000-8000-000000000001','b5600000-0000-4000-8000-000000000001',current_date-2,'satisfied','monthly_review','Snapshot Monthly Review','weekly',current_date-30,now(),null),
 ('b5800000-0000-4000-8000-000000000005','b5200000-0000-4000-8000-000000000001','b5700000-0000-4000-8000-000000000001','b5600000-0000-4000-8000-000000000001',current_date-1,'waived','monthly_review','Snapshot Monthly Review','weekly',current_date-30,null,now()),
 ('b5800000-0000-4000-8000-000000000006','b5200000-0000-4000-8000-000000000001','b5700000-0000-4000-8000-000000000001','b5600000-0000-4000-8000-000000000001',current_date-7,'open','monthly_review','Completed Handoff Review','weekly',current_date-30,null,null),
 ('b5800000-0000-4000-8000-000000000007','b5200000-0000-4000-8000-000000000001','b5700000-0000-4000-8000-000000000001','b5600000-0000-4000-8000-000000000001',current_date-6,'open','monthly_review','Canceled Handoff Review','weekly',current_date-30,null,null),
 ('b5800000-0000-4000-8000-000000000008','b5200000-0000-4000-8000-000000000001','b5700000-0000-4000-8000-000000000001','b5600000-0000-4000-8000-000000000001',current_date-5,'open','monthly_review','Rehandoff Review','weekly',current_date-30,null,null),
 ('b5800000-0000-4000-8000-000000000009','b5200000-0000-4000-8000-000000000001','b5700000-0000-4000-8000-000000000002','b5600000-0000-4000-8000-000000000002',current_date-4,'open','ended_review','Ended Service Review','weekly',current_date-30,null,null),
 ('b5800000-0000-4000-8000-000000000010','b5200000-0000-4000-8000-000000000001','b5700000-0000-4000-8000-000000000003','b5600000-0000-4000-8000-000000000001',current_date-4,'open','retired_review','Retired Review','weekly',current_date-30,null,null),
 ('b5800000-0000-4000-8000-000000000011','b5200000-0000-4000-8000-000000000001','b5700000-0000-4000-8000-000000000002','b5600000-0000-4000-8000-000000000002',current_date+1,'open','ended_review','Ended Future Review','weekly',current_date-30,null,null),
 ('b5800000-0000-4000-8000-000000000012','b5200000-0000-4000-8000-000000000001','b5700000-0000-4000-8000-000000000003','b5600000-0000-4000-8000-000000000001',current_date+1,'open','retired_review','Retired Future Review','weekly',current_date-30,null,null),
 ('b5800000-0000-4000-8000-000000000013','b5200000-0000-4000-8000-000000000001','b5700000-0000-4000-8000-000000000001','b5600000-0000-4000-8000-000000000001',current_date-8,'open','monthly_review','Historical Handoff Review','weekly',current_date-30,null,null),
 ('b5800000-0000-4000-8000-000000000014','b5200000-0000-4000-8000-000000000001','b5700000-0000-4000-8000-000000000004','b5600000-0000-4000-8000-000000000003',current_date,'open','other_sales_review','Other Sales Review','weekly',current_date-30,null,null),
 ('b5800000-0000-4000-8000-000000000015','b5200000-0000-4000-8000-000000000002','b5700000-0000-4000-8000-000000000005','b5600000-0000-4000-8000-000000000004',current_date-1,'open','other_tenant_review','Other Tenant Review','weekly',current_date-30,null,null);

-- The same calendar date is today in UTC+14 and strictly future in UTC-12 at
-- the same captured wall-clock instant; this pair has no same-date overlap.
with east_today as (
  select pg_catalog.timezone(
    'Pacific/Kiritimati', pg_catalog.statement_timestamp()
  )::date as scheduled_on
)
insert into public.service_obligation_occurrences(
  id,organization_id,service_obligation_id,client_service_id,scheduled_on,
  status,obligation_code_snapshot,obligation_title_snapshot,
  schedule_type_snapshot,anchor_on_snapshot
)
select
  occurrence.id, occurrence.organization_id, occurrence.obligation_id,
  occurrence.client_service_id, east_today.scheduled_on, 'open',
  occurrence.code, occurrence.title, 'weekly', current_date-30
from east_today
cross join (values
 ('b5800000-0000-4000-8000-000000000016'::uuid,'b5200000-0000-4000-8000-000000000003'::uuid,'b5700000-0000-4000-8000-000000000006'::uuid,'b5600000-0000-4000-8000-000000000005'::uuid,'east_review','East Review'),
 ('b5800000-0000-4000-8000-000000000017'::uuid,'b5200000-0000-4000-8000-000000000004'::uuid,'b5700000-0000-4000-8000-000000000007'::uuid,'b5600000-0000-4000-8000-000000000006'::uuid,'west_review','West Review')
) occurrence(id,organization_id,obligation_id,client_service_id,code,title);

insert into public.tasks(
  id,organization_id,title,status,priority,assignee_membership_id,
  created_by_membership_id,completed_at,canceled_at,related_entity_type,
  related_entity_id,origin
) values
 ('b5900000-0000-4000-8000-000000000001','b5200000-0000-4000-8000-000000000001','Handle due review','open','normal','b5300000-0000-4000-8000-000000000002','b5300000-0000-4000-8000-000000000001',null,null,'service_obligation_occurrence','b5800000-0000-4000-8000-000000000002','service_occurrence'),
 ('b5900000-0000-4000-8000-000000000002','b5200000-0000-4000-8000-000000000001','Historical completed handoff','completed','normal',null,'b5300000-0000-4000-8000-000000000001',now(),null,'service_obligation_occurrence','b5800000-0000-4000-8000-000000000006','service_occurrence'),
 ('b5900000-0000-4000-8000-000000000003','b5200000-0000-4000-8000-000000000001','Historical canceled handoff','canceled','normal',null,'b5300000-0000-4000-8000-000000000001',null,now(),'service_obligation_occurrence','b5800000-0000-4000-8000-000000000007','service_occurrence'),
 ('b5900000-0000-4000-8000-000000000004','b5200000-0000-4000-8000-000000000001','First completed handoff','completed','normal',null,'b5300000-0000-4000-8000-000000000001',now(),null,'service_obligation_occurrence','b5800000-0000-4000-8000-000000000008','service_occurrence'),
 ('b5900000-0000-4000-8000-000000000005','b5200000-0000-4000-8000-000000000001','Current active rehandoff','in_progress','high','b5300000-0000-4000-8000-000000000010','b5300000-0000-4000-8000-000000000001',null,null,'service_obligation_occurrence','b5800000-0000-4000-8000-000000000008','service_occurrence'),
 ('b5900000-0000-4000-8000-000000000006','b5200000-0000-4000-8000-000000000001','Satisfied occurrence handoff','open','normal',null,'b5300000-0000-4000-8000-000000000001',null,null,'service_obligation_occurrence','b5800000-0000-4000-8000-000000000004','service_occurrence'),
 ('b5900000-0000-4000-8000-000000000007','b5200000-0000-4000-8000-000000000001','Waived occurrence handoff','open','normal',null,'b5300000-0000-4000-8000-000000000001',null,null,'service_obligation_occurrence','b5800000-0000-4000-8000-000000000005','service_occurrence'),
 ('b5900000-0000-4000-8000-000000000008','b5200000-0000-4000-8000-000000000001','Old completed history one','completed','normal',null,'b5300000-0000-4000-8000-000000000001',now(),null,'service_obligation_occurrence','b5800000-0000-4000-8000-000000000013','service_occurrence'),
 ('b5900000-0000-4000-8000-000000000009','b5200000-0000-4000-8000-000000000001','Old canceled history two','canceled','normal',null,'b5300000-0000-4000-8000-000000000001',null,now(),'service_obligation_occurrence','b5800000-0000-4000-8000-000000000013','service_occurrence');

set local role authenticated;
set local "request.jwt.claim.sub" = 'b5100000-0000-4000-8000-000000000001';

reset role;
update public.organizations set timezone_confirmed=false
where id='b5200000-0000-4000-8000-000000000001';
set local role authenticated;
set local "request.jwt.claim.sub" = 'b5100000-0000-4000-8000-000000000001';
select is((select count(*) from public.get_service_operational_attention(
  'b5200000-0000-4000-8000-000000000001'
)),9::bigint,'raw Service due-work evidence remains authoritative while timezone is unconfirmed');
select is((select count(*) from public.get_command_center_service_attention(
  'b5200000-0000-4000-8000-000000000001',100
)),0::bigint,'Command Center suppresses scheduled Service urgency while timezone is unconfirmed');
select is((select count(*) from public.get_command_center_operational_attention(
  'b5200000-0000-4000-8000-000000000001',100
) where condition_code='organization_timezone_unconfirmed'),1::bigint,
  'suppressed Service urgency is replaced by one authoritative configuration blocker');
reset role;
update public.organizations set timezone_confirmed=true
where id='b5200000-0000-4000-8000-000000000001';
set local role authenticated;
set local "request.jwt.claim.sub" = 'b5100000-0000-4000-8000-000000000001';

select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001')),9::bigint,'Owner receives all nine authoritative due occurrence rows');
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') where condition_code='service_occurrence_overdue'),7::bigint,'seven open overdue occurrences are emitted');
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') where condition_code='service_occurrence_due_today'),2::bigint,'two open due-today occurrences are emitted');
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') where subject_id='b5800000-0000-4000-8000-000000000003'),0::bigint,'future occurrence is not emitted');
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') where subject_id='b5800000-0000-4000-8000-000000000004'),0::bigint,'satisfied occurrence is suppressed even with an active Task');
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') where subject_id='b5800000-0000-4000-8000-000000000005'),0::bigint,'waived occurrence is suppressed even with an active Task');
select ok((select days_relative=-3 and severity='action_required' and can_act from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') where subject_id='b5800000-0000-4000-8000-000000000001'),'overdue uses negative Organization-local days and advisory Owner action');
select ok((select not has_active_task_handoff and active_task_handoff_status is null and active_task_handoff_title is null and active_task_handoff_assignee_display_name is null from public.get_command_center_service_attention('b5200000-0000-4000-8000-000000000001',100) where subject_id='b5800000-0000-4000-8000-000000000001'),'Command Center preserves the exact null handoff tuple when no active Task exists');
select ok((select days_relative=0 and condition_code='service_occurrence_due_today' from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') where subject_id='b5800000-0000-4000-8000-000000000002'),'today is due today, never overdue');
select ok((select has_active_task_handoff and active_task_handoff_status='open' and active_task_handoff_title='Handle due review' and active_task_handoff_assignee_display_name='G5A Administrator' from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') where subject_id='b5800000-0000-4000-8000-000000000002'),'due-today active handoff is projected on the one occurrence row');
select ok((select has_active_task_handoff and active_task_handoff_status='open' and active_task_handoff_title='Handle due review' and active_task_handoff_assignee_display_name='G5A Administrator' from public.get_command_center_service_attention('b5200000-0000-4000-8000-000000000001',100) where subject_id='b5800000-0000-4000-8000-000000000002'),'Owner retains safe active-handoff content through the Command Center wrapper');
select ok((select not has_active_task_handoff and active_task_handoff_status is null and active_task_handoff_title is null from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') where subject_id='b5800000-0000-4000-8000-000000000006'),'completed historical Task does not resolve or actively hand off the occurrence');
select ok((select not has_active_task_handoff from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') where subject_id='b5800000-0000-4000-8000-000000000007'),'canceled historical Task does not resolve or actively hand off the occurrence');
select ok((select has_active_task_handoff and active_task_handoff_status='in_progress' and active_task_handoff_title='Current active rehandoff' and active_task_handoff_assignee_display_name='G5A Inactive Member (inactive)' from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') where subject_id='b5800000-0000-4000-8000-000000000008'),'terminal history plus active re-handoff projects only current bounded state');
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') where subject_id='b5800000-0000-4000-8000-000000000013'),1::bigint,'multiple historical terminal Tasks cannot inflate occurrence rows');
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') where subject_id='b5800000-0000-4000-8000-000000000009'),1::bigint,'open unresolved work remains attention after its parent Service ended');
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') where subject_id='b5800000-0000-4000-8000-000000000010'),1::bigint,'open unresolved work remains attention after its Obligation retired');
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') where subject_id in ('b5800000-0000-4000-8000-000000000011','b5800000-0000-4000-8000-000000000012')),0::bigint,'future occurrences under ended or retired parents do not fabricate attention');
select ok((select display_title='Snapshot Monthly Review is overdue' and display_detail='G5A Owned Client · G5A Website Care · scheduled '||(current_date-3)::text from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') where subject_id='b5800000-0000-4000-8000-000000000001'),'title uses occurrence-time Obligation snapshot while detail uses current Client and Service display identity');
select ok((select attention_key ~ '^soa1_[0-9a-f]{64}$' and subject_type='service_obligation_occurrence' and subject_id='b5800000-0000-4000-8000-000000000001' from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') where subject_id='b5800000-0000-4000-8000-000000000001'),'attention identity is opaque and subject identity is the authoritative occurrence');
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001')),(select count(distinct attention_key) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001')),'attention keys are unique');
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') where action_code<>'service_obligation_review'),0::bigint,'occurrence actions use only the closed canonical Obligation-detail action code');

select ok(pg_catalog.strpos(pg_catalog.pg_get_function_result('public.get_service_operational_attention(uuid,integer)'::regprocedure),'task_id')=0,'DTO exposes no Task identifier or hidden Task count');
select ok(pg_catalog.strpos(pg_catalog.pg_get_function_result('public.get_service_operational_attention(uuid,integer)'::regprocedure),'membership')=0,'DTO exposes no Membership identifier');
select ok(pg_catalog.strpos(pg_catalog.pg_get_function_result('public.get_service_operational_attention(uuid,integer)'::regprocedure),'operation')=0,'DTO exposes no operation, event, evidence, or audit identifier');
select ok(pg_catalog.strpos(pg_catalog.pg_get_function_result('public.get_service_operational_attention(uuid,integer)'::regprocedure),'count')=0,'DTO exposes no hidden total count');
select ok(pg_catalog.strpos(pg_catalog.pg_get_function_result('public.get_service_operational_attention(uuid,integer)'::regprocedure),'amount')=0,'DTO exposes no financial amount');
select ok(pg_catalog.strpos(pg_catalog.pg_get_function_result('public.get_service_operational_attention(uuid,integer)'::regprocedure),'artwork')=0,'DTO exposes no advertising or artwork evidence');
select ok((select pg_catalog.string_agg(row_to_json(attention)::text,' ') not like '%b5900000-%' and pg_catalog.string_agg(row_to_json(attention)::text,' ') not like '%b5300000-%' from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') as attention),'display and DTO disclose neither Task nor Membership UUIDs');

reset role;
create temporary table g5c_attention_identity as
select attention_key
from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001')
where subject_id='b5800000-0000-4000-8000-000000000001';
grant select on g5c_attention_identity to authenticated;
insert into public.tasks(
  id,organization_id,title,status,priority,assignee_membership_id,
  created_by_membership_id,completed_at,canceled_at,related_entity_type,
  related_entity_id,origin
) values (
  'b5900000-0000-4000-8000-000000000010','b5200000-0000-4000-8000-000000000001',
  'G5C active identity handoff','open','normal',null,
  'b5300000-0000-4000-8000-000000000001',null,null,
  'service_obligation_occurrence','b5800000-0000-4000-8000-000000000001',
  'service_occurrence'
);
set local role authenticated;
select is(
  (select attention_key from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') where subject_id='b5800000-0000-4000-8000-000000000001'),
  (select attention_key from g5c_attention_identity),
  'active Task handoff does not change occurrence attention identity'
);
select ok(
  (select count(*)=1 and pg_catalog.bool_and(has_active_task_handoff) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') where subject_id='b5800000-0000-4000-8000-000000000001'),
  'active Task handoff retains exactly one occurrence attention row'
);
reset role;
update public.tasks
set status='completed', completed_at=now()
where id='b5900000-0000-4000-8000-000000000010';
set local role authenticated;
select is(
  (select attention_key from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') where subject_id='b5800000-0000-4000-8000-000000000001'),
  (select attention_key from g5c_attention_identity),
  'Task completion does not change unresolved occurrence attention identity'
);
select ok(
  (select count(*)=1 and not pg_catalog.bool_or(has_active_task_handoff) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') where subject_id='b5800000-0000-4000-8000-000000000001'),
  'Task completion retains one occurrence row without active handoff context'
);
reset role;
insert into public.tasks(
  id,organization_id,title,status,priority,assignee_membership_id,
  created_by_membership_id,completed_at,canceled_at,related_entity_type,
  related_entity_id,origin
) values (
  'b5900000-0000-4000-8000-000000000011','b5200000-0000-4000-8000-000000000001',
  'G5C active identity re-handoff','in_progress','normal',null,
  'b5300000-0000-4000-8000-000000000001',null,null,
  'service_obligation_occurrence','b5800000-0000-4000-8000-000000000001',
  'service_occurrence'
);
set local role authenticated;
select is(
  (select attention_key from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') where subject_id='b5800000-0000-4000-8000-000000000001'),
  (select attention_key from g5c_attention_identity),
  're-handoff does not change unresolved occurrence attention identity'
);
select ok(
  (select count(*)=1 and pg_catalog.bool_and(has_active_task_handoff) and pg_catalog.bool_and(active_task_handoff_title='G5C active identity re-handoff') from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') where subject_id='b5800000-0000-4000-8000-000000000001'),
  're-handoff retains exactly one occurrence row with current active context'
);

set local "request.jwt.claim.sub" = 'b5100000-0000-4000-8000-000000000002';
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001')),9::bigint,'Administrator receives equivalent organization-wide attention');
select ok((select pg_catalog.bool_and(can_act) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001')),'Administrator receives advisory direct occurrence action');

set local "request.jwt.claim.sub" = 'b5100000-0000-4000-8000-000000000003';
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001')),9::bigint,'Sales Manager receives accepted organization-wide operational visibility');
select ok((select not pg_catalog.bool_or(can_act) and pg_catalog.bool_and(queue_scope='organization') from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001')),'Sales Manager visibility confers no occurrence mutation authority');
select ok((select has_active_task_handoff and active_task_handoff_title='Restricted Task follow-up' and active_task_handoff_assignee_display_name is null from public.get_command_center_service_attention('b5200000-0000-4000-8000-000000000001',100) where subject_id='b5800000-0000-4000-8000-000000000002'),'non-supervisory Command Center readers receive fixed active-handoff redaction');

set local "request.jwt.claim.sub" = 'b5100000-0000-4000-8000-000000000004';
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001')),7::bigint,'Salesperson receives only accepted primary-account-owned active-Obligation scope');
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001') where client_id='b5400000-0000-4000-8000-000000000002'),0::bigint,'another Salesperson Client never leaks');
select ok((select not pg_catalog.bool_or(can_act) and pg_catalog.bool_and(queue_scope='personal') from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001')),'Salesperson rows are personal read-only projection');

set local "request.jwt.claim.sub" = 'b5100000-0000-4000-8000-000000000005';
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001')),1::bigint,'second Salesperson receives only their own Client occurrence');

set local "request.jwt.claim.sub" = 'b5100000-0000-4000-8000-000000000006';
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001')),0::bigint,'Finance receives no Service Occurrence operational attention');

set local "request.jwt.claim.sub" = 'b5100000-0000-4000-8000-000000000007';
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001')),0::bigint,'Designer receives no generic Client Service operational attention');

set local "request.jwt.claim.sub" = 'b5100000-0000-4000-8000-000000000008';
select throws_ok($$select * from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001')$$,'42501','NOT_AUTHORIZED','Advertiser/external actor is denied');

set local "request.jwt.claim.sub" = 'b5100000-0000-4000-8000-000000000009';
select throws_ok($$select * from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001')$$,'42501','NOT_AUTHORIZED','inactive Profile is denied');

set local "request.jwt.claim.sub" = 'b5100000-0000-4000-8000-000000000010';
select throws_ok($$select * from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001')$$,'42501','NOT_AUTHORIZED','inactive Membership is denied');

set local "request.jwt.claim.sub" = 'b5100000-0000-4000-8000-000000000011';
select throws_ok($$select * from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001')$$,'42501','NOT_AUTHORIZED','wrong selected Organization is denied');

set local "request.jwt.claim.sub" = 'b5100000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000002')$$,'42501','NOT_AUTHORIZED','cross-tenant request is denied before data disclosure');
select throws_ok($$select * from public.get_command_center_service_attention('b5200000-0000-4000-8000-000000000002',100)$$,'42501','NOT_AUTHORIZED','Command Center wrapper denies a cross-tenant request before disclosure');

set local "request.jwt.claim.sub" = 'b5100000-0000-4000-8000-000000000013';
select is((select condition_code from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000003')),'service_occurrence_due_today','UTC+14 Organization evaluates its local today');
set local "request.jwt.claim.sub" = 'b5100000-0000-4000-8000-000000000014';
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000004')),0::bigint,'same instant and calendar date is future in UTC-12, proving Organization timezone projection');

reset role;
update public.organizations set timezone='Not/A_Timezone'
where id='b5200000-0000-4000-8000-000000000001';
set local role authenticated;
set local "request.jwt.claim.sub" = 'b5100000-0000-4000-8000-000000000001';
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001')),1::bigint,'invalid timezone yields one bounded Owner configuration row');
select ok((select condition_code='service_operational_timezone_invalid' and severity='critical' and subject_type='organization_configuration' and client_id is null and scheduled_on is null and action_code='service_configuration_review' from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001')),'invalid timezone configuration row is bounded and contains no Service detail');
set local "request.jwt.claim.sub" = 'b5100000-0000-4000-8000-000000000002';
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001')),1::bigint,'invalid timezone yields one bounded Administrator configuration row');
set local "request.jwt.claim.sub" = 'b5100000-0000-4000-8000-000000000003';
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001')),0::bigint,'invalid timezone leaks no configuration or UTC-fallback rows to Sales Manager');
set local "request.jwt.claim.sub" = 'b5100000-0000-4000-8000-000000000004';
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001')),0::bigint,'invalid timezone leaks no configuration or UTC-fallback rows to Salesperson');
reset role;
update public.organizations set timezone='UTC'
where id='b5200000-0000-4000-8000-000000000001';
update public.organizations set timezone_confirmed=true
where id='b5200000-0000-4000-8000-000000000001';

set local role authenticated;
set local "request.jwt.claim.sub" = 'b5100000-0000-4000-8000-000000000001';
select throws_ok($$select * from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001',null)$$,'22023','SERVICE_ATTENTION_INVALID_INPUT','null limit rejected');
select throws_ok($$select * from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001',0)$$,'22023','SERVICE_ATTENTION_INVALID_INPUT','zero limit rejected');
select throws_ok($$select * from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001',201)$$,'22023','SERVICE_ATTENTION_INVALID_INPUT','limit 201 rejected');
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001',1)),1::bigint,'limit 1 accepted');
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001',200)),9::bigint,'limit 200 accepted');
select is((select subject_id from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001',1)),'b5800000-0000-4000-8000-000000000013'::uuid,'ordering happens before limit and returns the oldest overdue occurrence');
select results_eq(
  $$select condition_code from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001',200) group by condition_code order by min(case condition_code when 'service_occurrence_overdue' then 1 else 2 end)$$,
  array['service_occurrence_overdue','service_occurrence_due_today']::text[],
  'all overdue rows precede due-today rows'
);
select results_eq(
  $$select subject_id from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001',200) where scheduled_on=current_date-4 order by subject_id$$,
  $$select subject_id from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001',200) where scheduled_on=current_date-4$$,
  'UUID tie-break ordering is deterministic'
);

reset role;
insert into public.service_obligations(
  organization_id,client_service_id,code,title,status,schedule_type,anchor_on
)
select
  'b5200000-0000-4000-8000-000000000001',
  'b5600000-0000-4000-8000-000000000001',
  'bulk_' || series::text,
  'Bulk Review ' || series::text,
  'active','one_time',current_date-10
from pg_catalog.generate_series(1,101) as series;
insert into public.service_obligation_occurrences(
  organization_id,service_obligation_id,client_service_id,scheduled_on,status,
  obligation_code_snapshot,obligation_title_snapshot,schedule_type_snapshot,
  anchor_on_snapshot
)
select
  obligation.organization_id,obligation.id,obligation.client_service_id,
  current_date-10,'open',obligation.code,obligation.title,'one_time',current_date-10
from public.service_obligations as obligation
where obligation.organization_id='b5200000-0000-4000-8000-000000000001'
  and obligation.code like 'bulk\_%' escape '\';

set local role authenticated;
set local "request.jwt.claim.sub" = 'b5100000-0000-4000-8000-000000000001';
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001')),100::bigint,'default limit is exactly 100');
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001',200)),110::bigint,'limit 200 returns all 110 fixture conditions without a hidden total');
select is((select min(scheduled_on) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001',1)),current_date-10,'ordering precedes limiting across a representative bounded fixture');
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001',200)),(select count(distinct attention_key) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001',200)),'opaque attention identity cannot duplicate under representative cardinality');

select ok(pg_catalog.strpos(pg_catalog.pg_get_functiondef('public.get_service_operational_attention(uuid,integer)'::regprocedure),'get_operational_attention')=0,'G5A does not call or merge F1 operational attention');
select ok(pg_catalog.strpos(pg_catalog.pg_get_functiondef('public.get_service_operational_attention(uuid,integer)'::regprocedure),'get_task_operational_follow_up')=0,'G5A does not call or merge F6A Task follow-up');
select ok(pg_catalog.strpos(pg_catalog.pg_get_functiondef('public.get_operational_attention(uuid,integer)'::regprocedure),'get_service_operational_attention')=0,'F1 function remains independent of G5A');
select ok(pg_catalog.strpos(pg_catalog.pg_get_functiondef('public.get_task_operational_follow_up(uuid,integer)'::regprocedure),'get_service_operational_attention')=0,'F6A function remains independent of G5A');
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001',200) where subject_type not in ('organization_configuration','service_obligation_occurrence')),0::bigint,'G5A emits no Task follow-up or F1 business subject');
select is((select count(*) from public.get_service_operational_attention('b5200000-0000-4000-8000-000000000001',200) where condition_code not in ('service_occurrence_overdue','service_occurrence_due_today','service_operational_timezone_invalid')),0::bigint,'G5A condition taxonomy stays closed and distinct');

select * from finish();
rollback;

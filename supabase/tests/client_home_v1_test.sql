begin;
create extension if not exists pgtap;
select no_plan();

select has_function(
  'public', 'get_client_home', array['uuid','integer'],
  'Client Home is exposed through one bounded RPC'
);
select function_privs_are(
  'public', 'get_client_home', array['uuid','integer'],
  'authenticated', array['EXECUTE'],
  'authenticated is the only application execution role'
);
select has_function(
  'public', 'get_finalized_client_service_report_focus', array['uuid','text'],
  'finalized report focus is exposed through one exact RPC'
);
select function_privs_are(
  'public', 'get_finalized_client_service_report_focus', array['uuid','text'],
  'authenticated', array['EXECUTE'],
  'authenticated is the only application execution role for report focus'
);
select ok(
  not pg_catalog.has_function_privilege(
    'authenticated', 'public.resolve_client_home_actor(uuid)', 'EXECUTE'
  ), 'actor resolution remains private'
);
select ok(
  not pg_catalog.has_function_privilege(
    'authenticated', 'public.client_home_safe_label(text,text,integer)', 'EXECUTE'
  ), 'safe-label implementation remains private'
);

insert into auth.users(
  id, email, encrypted_password, raw_user_meta_data, created_at, updated_at
) values
  ('fa100000-0000-4000-8000-000000000001','home-owner@example.com','x','{}',now(),now()),
  ('fa100000-0000-4000-8000-000000000002','home-admin@example.com','x','{}',now(),now()),
  ('fa100000-0000-4000-8000-000000000003','home-sales@example.com','x','{}',now(),now()),
  ('fa100000-0000-4000-8000-000000000004','home-managed@example.com','x','{}',now(),now()),
  ('fa100000-0000-4000-8000-000000000005','home-helper@example.com','x','{}',now(),now()),
  ('fa100000-0000-4000-8000-000000000006','home-quiet@example.com','x','{}',now(),now());

insert into public.organizations(id, name, timezone, timezone_confirmed, status) values
  ('fa200000-0000-4000-8000-000000000001','Home Client','America/New_York',true,'active'),
  ('fa200000-0000-4000-8000-000000000002','Home Provider','America/New_York',true,'active'),
  ('fa200000-0000-4000-8000-000000000003','Quiet Client','America/Chicago',true,'active');

insert into public.organization_memberships(
  id, organization_id, user_id, role, status
) values
  ('fa300000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000001','fa100000-0000-4000-8000-000000000001','owner','active'),
  ('fa300000-0000-4000-8000-000000000002','fa200000-0000-4000-8000-000000000001','fa100000-0000-4000-8000-000000000002','administrator','active'),
  ('fa300000-0000-4000-8000-000000000003','fa200000-0000-4000-8000-000000000001','fa100000-0000-4000-8000-000000000003','salesperson','active'),
  ('fa300000-0000-4000-8000-000000000004','fa200000-0000-4000-8000-000000000002','fa100000-0000-4000-8000-000000000004','owner','active'),
  ('fa300000-0000-4000-8000-000000000005','fa200000-0000-4000-8000-000000000001','fa100000-0000-4000-8000-000000000004','salesperson','archived'),
  ('fa300000-0000-4000-8000-000000000006','fa200000-0000-4000-8000-000000000002','fa100000-0000-4000-8000-000000000005','owner','active'),
  ('fa300000-0000-4000-8000-000000000007','fa200000-0000-4000-8000-000000000001','fa100000-0000-4000-8000-000000000005','salesperson','archived'),
  ('fa300000-0000-4000-8000-000000000008','fa200000-0000-4000-8000-000000000003','fa100000-0000-4000-8000-000000000006','owner','active');

insert into public.profiles(
  id, display_name, normalized_email, active_organization_id, status
) values
  ('fa100000-0000-4000-8000-000000000001','Home Owner','home-owner@example.com','fa200000-0000-4000-8000-000000000001','active'),
  ('fa100000-0000-4000-8000-000000000002','Home Admin','home-admin@example.com','fa200000-0000-4000-8000-000000000001','active'),
  ('fa100000-0000-4000-8000-000000000003','Home Sales','home-sales@example.com','fa200000-0000-4000-8000-000000000001','active'),
  ('fa100000-0000-4000-8000-000000000004','Managed Operator','home-managed@example.com','fa200000-0000-4000-8000-000000000001','active'),
  ('fa100000-0000-4000-8000-000000000005','Second Operator','home-helper@example.com','fa200000-0000-4000-8000-000000000002','active'),
  ('fa100000-0000-4000-8000-000000000006','Quiet Owner','home-quiet@example.com','fa200000-0000-4000-8000-000000000003','active');

insert into public.clients(id, organization_id, name, normalized_name, status)
values ('fa400000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000001',
  'Home Dental','home dental','active');
insert into public.service_definitions(id, organization_id, code, name, status)
values ('fa410000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000001',
  'website_care','Website Care','active');
insert into public.client_services(
  id, organization_id, client_id, service_definition_id, status,
  primary_owner_membership_id, started_on
) values ('fa420000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000001',
  'fa400000-0000-4000-8000-000000000001','fa410000-0000-4000-8000-000000000001',
  'active','fa300000-0000-4000-8000-000000000001',current_date - 30);
insert into public.service_obligations(
  id, organization_id, client_service_id, code, title, status, schedule_type, anchor_on
) values ('fa430000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000001',
  'fa420000-0000-4000-8000-000000000001','monthly_review','Monthly review','active','monthly',current_date - 30);
insert into public.service_obligation_occurrences(
  id, organization_id, service_obligation_id, client_service_id, scheduled_on,
  status, obligation_code_snapshot, obligation_title_snapshot,
  schedule_type_snapshot, anchor_on_snapshot
) values ('fa440000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000001',
  'fa430000-0000-4000-8000-000000000001','fa420000-0000-4000-8000-000000000001',
  current_date + 2,'open','monthly_review','Monthly review','monthly',current_date - 30);

insert into public.client_requests(
  id, organization_id, client_id, kind, title, instructions,
  created_by_membership_id, responsible_owner_membership_id, channel, sensitivity
) values
  ('fa450000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000001',
    'fa400000-0000-4000-8000-000000000001','approval','Private launch plan','Use the agreed channel.',
    'fa300000-0000-4000-8000-000000000001','fa300000-0000-4000-8000-000000000001','email','restricted'),
  ('fa450000-0000-4000-8000-000000000002','fa200000-0000-4000-8000-000000000001',
    'fa400000-0000-4000-8000-000000000001','information','Confirm opening hours','Use the agreed channel.',
    'fa300000-0000-4000-8000-000000000001','fa300000-0000-4000-8000-000000000001','email','standard');

insert into public.client_service_reports(
  id, organization_id, client_service_id, revision
) values ('fa460000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000001',
  'fa420000-0000-4000-8000-000000000001',2);
insert into public.client_service_report_snapshots(
  id, organization_id, report_id, client_service_id, report_revision,
  supersedes_snapshot_id, window_start, window_end, organization_timezone,
  client_name, service_code, service_name, service_status,
  request_lineage_available, expected_occurrence_count,
  materialized_occurrence_count, satisfied_occurrence_count,
  waived_occurrence_count, open_occurrence_count, overdue_occurrence_count,
  on_time_satisfied_count, priority_code, summary_text,
  operator_summary_text, operator_priorities_text, evaluated_source_count,
  finalized_by_membership_id, finalized_at
) values
  ('fa470000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000001',
    'fa460000-0000-4000-8000-000000000001','fa420000-0000-4000-8000-000000000001',1,
    null,current_date - 30,current_date - 16,'America/New_York','Home Dental','website_care',
    'Website Care','active',false,0,0,0,0,0,0,0,'no_evidence','No accepted evidence.',
    'Older finalized summary.','Older priorities.',0,'fa300000-0000-4000-8000-000000000001',now() - interval '1 day'),
  ('fa470000-0000-4000-8000-000000000002','fa200000-0000-4000-8000-000000000001',
    'fa460000-0000-4000-8000-000000000001','fa420000-0000-4000-8000-000000000001',2,
    'fa470000-0000-4000-8000-000000000001',current_date - 15,current_date,'America/New_York',
    'Home Dental','website_care','Website Care','active',false,0,0,0,0,0,0,0,'healthy',
    'Accepted evidence is current.','Current finalized summary.','Review next month priorities.',0,
    'fa300000-0000-4000-8000-000000000001',now());

set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','fa100000-0000-4000-8000-000000000001',true);

select is((select pg_catalog.count(*) from public.get_client_home(
  'fa200000-0000-4000-8000-000000000001',40) where section_code = 'needs_attention'),
  2::bigint, 'Owner sees Organization-wide Client Request attention');
select is((select headline_text from public.get_client_home(
  'fa200000-0000-4000-8000-000000000001',40)
  where reason_code = 'client_request_waiting' and headline_text like 'A private%'),
  'A private Client Request needs your attention.', 'restricted Request title is replaced');
select ok(not exists(select 1 from public.get_client_home(
  'fa200000-0000-4000-8000-000000000001',40)
  where headline_text like '%Private launch plan%'), 'restricted title is absent');
select is((select destination_kind from public.get_client_home(
  'fa200000-0000-4000-8000-000000000001',40)
  where headline_text = 'Confirm opening hours'), 'client_request',
  'Client Request attention exposes only an opaque focused destination kind');
select matches((select destination_key from public.get_client_home(
  'fa200000-0000-4000-8000-000000000001',40)
  where headline_text = 'Confirm opening hours'), '^msp1_[0-9a-f]{64}$',
  'Client Request destination is opaque');
select is((select pg_catalog.count(*) from public.get_client_request_focus(
  'fa200000-0000-4000-8000-000000000001', (select destination_key
    from public.get_client_home('fa200000-0000-4000-8000-000000000001',40)
    where headline_text = 'Confirm opening hours'))), 1::bigint,
  'Client Home Request destination resolves through current Request authority');
select is((select operator_summary_text from public.get_client_home(
  'fa200000-0000-4000-8000-000000000001',40) where section_code = 'latest_report'),
  'Current finalized summary.', 'latest report uses only the current immutable revision');
select is((select pg_catalog.count(*) from public.get_client_home(
  'fa200000-0000-4000-8000-000000000001',40) where section_code = 'latest_report'),
  1::bigint, 'exactly one latest finalized report is returned');
select is((select destination_kind from public.get_client_home(
  'fa200000-0000-4000-8000-000000000001',40)
  where section_code = 'latest_report'), 'service_report',
  'latest report exposes the finalized snapshot destination kind');
select matches((select destination_key from public.get_client_home(
  'fa200000-0000-4000-8000-000000000001',40)
  where section_code = 'latest_report'), '^msp1_[0-9a-f]{64}$',
  'latest finalized snapshot destination is opaque');
select is((select pg_catalog.count(*)
  from public.get_finalized_client_service_report_focus(
    'fa200000-0000-4000-8000-000000000001', (select destination_key
      from public.get_client_home('fa200000-0000-4000-8000-000000000001',40)
      where section_code = 'latest_report'))), 1::bigint,
  'latest report destination resolves one exact immutable snapshot');
select throws_ok($$select * from public.get_finalized_client_service_report_focus(
  'fa200000-0000-4000-8000-000000000001','msp1_bad')$$,
  '42501', 'NOT_AUTHORIZED', 'malformed report focus fails closed');
select is((select pg_catalog.count(*) from public.get_client_home(
  'fa200000-0000-4000-8000-000000000001',40) where section_code = 'provider_work'),
  0::bigint, 'provider work is absent without active scoped relationship evidence');

reset role;
update public.organization_client_operations_entitlements set enabled = false
where organization_id = 'fa200000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config('request.jwt.claim.sub','fa100000-0000-4000-8000-000000000001',true);
select is((select pg_catalog.count(*) from public.get_client_home(
  'fa200000-0000-4000-8000-000000000001',40)
  where section_code = 'latest_report'), 0::bigint,
  'Home omits report destinations when Client Operations is disabled');
select throws_ok($$select * from public.get_finalized_client_service_report_focus(
  'fa200000-0000-4000-8000-000000000001',
  'msp1_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa')$$,
  '42501', 'NOT_AUTHORIZED', 'disabled entitlement denies report focus');
reset role;
update public.organization_client_operations_entitlements set enabled = true
where organization_id = 'fa200000-0000-4000-8000-000000000001';

insert into public.managed_service_relationships(
  id, provider_organization_id, client_organization_id, scopes, status
) values ('fa480000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000002',
  'fa200000-0000-4000-8000-000000000001',array['client_requests','service_delivery']::public.managed_service_scope[],'active');
insert into public.managed_service_operator_assignments(
  id, relationship_id, provider_organization_id, client_organization_id,
  operator_user_id, provider_membership_id, execution_membership_id,
  effective_role, scopes, status
) values
  ('fa490000-0000-4000-8000-000000000001','fa480000-0000-4000-8000-000000000001',
    'fa200000-0000-4000-8000-000000000002','fa200000-0000-4000-8000-000000000001',
    'fa100000-0000-4000-8000-000000000004','fa300000-0000-4000-8000-000000000004',
    'fa300000-0000-4000-8000-000000000005','salesperson',
    array['client_requests','service_delivery']::public.managed_service_scope[],'active'),
  ('fa490000-0000-4000-8000-000000000002','fa480000-0000-4000-8000-000000000001',
    'fa200000-0000-4000-8000-000000000002','fa200000-0000-4000-8000-000000000001',
    'fa100000-0000-4000-8000-000000000005','fa300000-0000-4000-8000-000000000006',
    'fa300000-0000-4000-8000-000000000007','salesperson',
    array['service_delivery']::public.managed_service_scope[],'active');
update public.profiles set active_managed_service_assignment_id =
  'fa490000-0000-4000-8000-000000000001'
where id = 'fa100000-0000-4000-8000-000000000004';

set local role authenticated;
select set_config('request.jwt.claim.sub','fa100000-0000-4000-8000-000000000001',true);
select is((select pg_catalog.count(*) from public.get_client_home(
  'fa200000-0000-4000-8000-000000000001',40) where reason_code = 'scheduled_service'),
  1::bigint, 'provider work is scope-gated and deduplicated across assignments');
select ok((select not evaluation_complete and is_truncated
  from public.get_client_home('fa200000-0000-4000-8000-000000000001',1) limit 1),
  'truncation explicitly prevents complete semantics');

select set_config('request.jwt.claim.sub','fa100000-0000-4000-8000-000000000002',true);
select lives_ok($$select * from public.get_client_home(
  'fa200000-0000-4000-8000-000000000001',40)$$, 'Administrator is authorized');
select set_config('request.jwt.claim.sub','fa100000-0000-4000-8000-000000000003',true);
select throws_ok($$select * from public.get_client_home(
  'fa200000-0000-4000-8000-000000000001',40)$$, '42501', 'NOT_AUTHORIZED',
  'non-Owner/Administrator is denied');
select set_config('request.jwt.claim.sub','fa100000-0000-4000-8000-000000000004',true);
select throws_ok($$select * from public.get_client_home(
  'fa200000-0000-4000-8000-000000000001',40)$$, '42501', 'NOT_AUTHORIZED',
  'active managed context is denied');
select set_config('request.jwt.claim.sub','fa100000-0000-4000-8000-000000000001',true);
select throws_ok($$select * from public.get_client_home(
  'fa200000-0000-4000-8000-000000000003',40)$$, '42501', 'NOT_AUTHORIZED',
  'wrong selected Organization is denied');
select throws_ok($$select * from public.get_client_home(
  'fa200000-0000-4000-8000-000000000001',51)$$, '22023', 'CLIENT_HOME_INVALID_INPUT',
  'invalid bound is rejected');

reset role;
update public.organizations set timezone_confirmed = false
where id = 'fa200000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config('request.jwt.claim.sub','fa100000-0000-4000-8000-000000000001',true);
select ok((select not evaluation_complete and organization_timezone is null
  from public.get_client_home('fa200000-0000-4000-8000-000000000001',40) limit 1),
  'unconfirmed timezone withholds complete semantics');
select set_config('request.jwt.claim.sub','fa100000-0000-4000-8000-000000000006',true);
select is((select pg_catalog.count(*) from public.get_client_home(
  'fa200000-0000-4000-8000-000000000003',40)), 1::bigint,
  'complete quiet Organization receives one sentinel row');
select ok((select section_code is null and evaluation_complete
  from public.get_client_home('fa200000-0000-4000-8000-000000000003',40)),
  'sentinel distinguishes complete no-attention state');

select * from finish();
rollback;

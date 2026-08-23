begin;
create extension if not exists pgtap;
select no_plan();

select has_function(
  'public', 'get_client_activity_timeline',
  array['uuid','uuid','integer','integer'],
  'Client activity is exposed through one bounded RPC'
);
select function_privs_are(
  'public', 'get_client_activity_timeline',
  array['uuid','uuid','integer','integer'],
  'authenticated', array['EXECUTE'],
  'authenticated is the only application execution role'
);
select ok(
  not pg_catalog.has_function_privilege(
    'authenticated',
    'public.client_activity_opaque_key(uuid,uuid,text,uuid)',
    'EXECUTE'
  ),
  'opaque-key derivation remains private'
);
select ok(
  not pg_catalog.has_function_privilege(
    'authenticated',
    'public.client_activity_actor_category(uuid,uuid)',
    'EXECUTE'
  ),
  'actor classification remains private'
);

insert into auth.users(
  id, email, encrypted_password, raw_user_meta_data, created_at, updated_at
) values
  ('e8100000-0000-4000-8000-000000000001','activity-owner@example.com','x','{}',now(),now()),
  ('e8100000-0000-4000-8000-000000000002','activity-admin@example.com','x','{}',now(),now()),
  ('e8100000-0000-4000-8000-000000000003','activity-sales@example.com','x','{}',now(),now()),
  ('e8100000-0000-4000-8000-000000000004','activity-all@example.com','x','{}',now(),now()),
  ('e8100000-0000-4000-8000-000000000005','activity-service@example.com','x','{}',now(),now()),
  ('e8100000-0000-4000-8000-000000000006','activity-core@example.com','x','{}',now(),now());

insert into public.organizations(
  id, name, timezone, timezone_confirmed, status
) values
  ('e8200000-0000-4000-8000-000000000001','Activity Provider','America/New_York',true,'active'),
  ('e8200000-0000-4000-8000-000000000002','Activity Client','America/New_York',true,'active');

insert into public.organization_memberships(
  id, organization_id, user_id, role, status
) values
  ('e8300000-0000-4000-8000-000000000001','e8200000-0000-4000-8000-000000000002','e8100000-0000-4000-8000-000000000001','owner','active'),
  ('e8300000-0000-4000-8000-000000000002','e8200000-0000-4000-8000-000000000002','e8100000-0000-4000-8000-000000000002','administrator','active'),
  ('e8300000-0000-4000-8000-000000000003','e8200000-0000-4000-8000-000000000002','e8100000-0000-4000-8000-000000000003','salesperson','active'),
  ('e8310000-0000-4000-8000-000000000004','e8200000-0000-4000-8000-000000000001','e8100000-0000-4000-8000-000000000004','owner','active'),
  ('e8310000-0000-4000-8000-000000000005','e8200000-0000-4000-8000-000000000001','e8100000-0000-4000-8000-000000000005','owner','active'),
  ('e8310000-0000-4000-8000-000000000006','e8200000-0000-4000-8000-000000000001','e8100000-0000-4000-8000-000000000006','owner','active'),
  ('e8320000-0000-4000-8000-000000000004','e8200000-0000-4000-8000-000000000002','e8100000-0000-4000-8000-000000000004','salesperson','archived'),
  ('e8320000-0000-4000-8000-000000000005','e8200000-0000-4000-8000-000000000002','e8100000-0000-4000-8000-000000000005','salesperson','archived'),
  ('e8320000-0000-4000-8000-000000000006','e8200000-0000-4000-8000-000000000002','e8100000-0000-4000-8000-000000000006','salesperson','archived');

insert into public.profiles(
  id, display_name, normalized_email, active_organization_id, status
) values
  ('e8100000-0000-4000-8000-000000000001','Activity Owner','activity-owner@example.com','e8200000-0000-4000-8000-000000000002','active'),
  ('e8100000-0000-4000-8000-000000000002','Activity Admin','activity-admin@example.com','e8200000-0000-4000-8000-000000000002','active'),
  ('e8100000-0000-4000-8000-000000000003','Activity Sales','activity-sales@example.com','e8200000-0000-4000-8000-000000000002','active'),
  ('e8100000-0000-4000-8000-000000000004','Activity All','activity-all@example.com','e8200000-0000-4000-8000-000000000002','active'),
  ('e8100000-0000-4000-8000-000000000005','Activity Service','activity-service@example.com','e8200000-0000-4000-8000-000000000002','active'),
  ('e8100000-0000-4000-8000-000000000006','Activity Core','activity-core@example.com','e8200000-0000-4000-8000-000000000002','active');

insert into public.clients(id, organization_id, name, normalized_name, status)
values
  ('e8400000-0000-4000-8000-000000000001','e8200000-0000-4000-8000-000000000002','Timeline Business','timeline business','active'),
  ('e8400000-0000-4000-8000-000000000002','e8200000-0000-4000-8000-000000000002','Quiet Business','quiet business','active');

insert into public.managed_service_relationships(
  id, provider_organization_id, client_organization_id, scopes, status
) values (
  'e8500000-0000-4000-8000-000000000001',
  'e8200000-0000-4000-8000-000000000001',
  'e8200000-0000-4000-8000-000000000002',
  array['client_core','client_requests','service_delivery']::public.managed_service_scope[],
  'active'
);

insert into public.managed_service_operator_assignments(
  id, relationship_id, provider_organization_id, client_organization_id,
  operator_user_id, provider_membership_id, execution_membership_id,
  effective_role, scopes, status
) values
  ('e8600000-0000-4000-8000-000000000004','e8500000-0000-4000-8000-000000000001',
    'e8200000-0000-4000-8000-000000000001','e8200000-0000-4000-8000-000000000002',
    'e8100000-0000-4000-8000-000000000004','e8310000-0000-4000-8000-000000000004',
    'e8320000-0000-4000-8000-000000000004','salesperson',
    array['client_core','client_requests','service_delivery']::public.managed_service_scope[],'active'),
  ('e8600000-0000-4000-8000-000000000005','e8500000-0000-4000-8000-000000000001',
    'e8200000-0000-4000-8000-000000000001','e8200000-0000-4000-8000-000000000002',
    'e8100000-0000-4000-8000-000000000005','e8310000-0000-4000-8000-000000000005',
    'e8320000-0000-4000-8000-000000000005','salesperson',
    array['client_core','service_delivery']::public.managed_service_scope[],'active'),
  ('e8600000-0000-4000-8000-000000000006','e8500000-0000-4000-8000-000000000001',
    'e8200000-0000-4000-8000-000000000001','e8200000-0000-4000-8000-000000000002',
    'e8100000-0000-4000-8000-000000000006','e8310000-0000-4000-8000-000000000006',
    'e8320000-0000-4000-8000-000000000006','salesperson',
    array['client_core']::public.managed_service_scope[],'active');

update public.profiles set active_managed_service_assignment_id = case id
  when 'e8100000-0000-4000-8000-000000000004' then 'e8600000-0000-4000-8000-000000000004'::uuid
  when 'e8100000-0000-4000-8000-000000000005' then 'e8600000-0000-4000-8000-000000000005'::uuid
  when 'e8100000-0000-4000-8000-000000000006' then 'e8600000-0000-4000-8000-000000000006'::uuid
end where id in (
  'e8100000-0000-4000-8000-000000000004',
  'e8100000-0000-4000-8000-000000000005',
  'e8100000-0000-4000-8000-000000000006'
);

insert into public.advertiser_contacts(
  id, organization_id, advertiser_id, client_id, name, status
) values (
  'e8700000-0000-4000-8000-000000000001',
  'e8200000-0000-4000-8000-000000000002', null,
  'e8400000-0000-4000-8000-000000000001', 'Timeline Contact', 'active'
);
insert into public.advertiser_locations(
  id, organization_id, advertiser_id, client_id, address_line_1,
  city, state, postal_code, status
) values (
  'e8710000-0000-4000-8000-000000000001',
  'e8200000-0000-4000-8000-000000000002', null,
  'e8400000-0000-4000-8000-000000000001', '12 Main Street',
  'Morgantown', 'WV', '26501', 'active'
);
insert into public.service_definitions(
  id, organization_id, code, name, status
) values (
  'e8720000-0000-4000-8000-000000000001',
  'e8200000-0000-4000-8000-000000000002',
  'timeline_care', 'Timeline Care', 'active'
);
insert into public.client_services(
  id, organization_id, client_id, service_definition_id, status,
  primary_owner_membership_id, started_on
) values (
  'e8730000-0000-4000-8000-000000000001',
  'e8200000-0000-4000-8000-000000000002',
  'e8400000-0000-4000-8000-000000000001',
  'e8720000-0000-4000-8000-000000000001', 'active',
  'e8300000-0000-4000-8000-000000000001', current_date - 60
);
insert into public.service_obligations(
  id, organization_id, client_service_id, code, title, status,
  schedule_type, anchor_on
) values (
  'e8740000-0000-4000-8000-000000000001',
  'e8200000-0000-4000-8000-000000000002',
  'e8730000-0000-4000-8000-000000000001',
  'monthly_review', 'Monthly review', 'active', 'monthly', current_date - 60
);
insert into public.service_obligation_occurrences(
  id, organization_id, service_obligation_id, client_service_id,
  scheduled_on, status, obligation_code_snapshot, obligation_title_snapshot,
  schedule_type_snapshot, anchor_on_snapshot, satisfied_at, created_at
) values (
  'e8750000-0000-4000-8000-000000000001',
  'e8200000-0000-4000-8000-000000000002',
  'e8740000-0000-4000-8000-000000000001',
  'e8730000-0000-4000-8000-000000000001', current_date,
  'satisfied', 'monthly_review', 'Monthly review', 'monthly',
  current_date - 60, now() - interval '4 hours', now() - interval '5 hours'
);
insert into public.service_occurrence_resolution_evidence(
  id, organization_id, occurrence_id, actor_membership_id,
  resolution_type, summary, created_at
) values (
  'e8760000-0000-4000-8000-000000000001',
  'e8200000-0000-4000-8000-000000000002',
  'e8750000-0000-4000-8000-000000000001',
  'e8300000-0000-4000-8000-000000000001',
  'manual_completion', 'Completed after review.', now() - interval '4 hours'
);
insert into public.client_requests(
  id, organization_id, client_id, kind, title, instructions,
  created_by_membership_id, responsible_owner_membership_id,
  channel, sensitivity
) values (
  'e8770000-0000-4000-8000-000000000001',
  'e8200000-0000-4000-8000-000000000002',
  'e8400000-0000-4000-8000-000000000001', 'approval',
  'Secret launch approval', 'Review in the agreed external channel.',
  'e8300000-0000-4000-8000-000000000001',
  'e8300000-0000-4000-8000-000000000001', 'email', 'restricted'
);

insert into public.client_events(
  id, organization_id, client_id, actor_membership_id, event_type, created_at
) values
  ('e8800000-0000-4000-8000-000000000001','e8200000-0000-4000-8000-000000000002','e8400000-0000-4000-8000-000000000001','e8300000-0000-4000-8000-000000000001','created',now() - interval '1 hour'),
  ('e8800000-0000-4000-8000-000000000002','e8200000-0000-4000-8000-000000000002','e8400000-0000-4000-8000-000000000001','e8300000-0000-4000-8000-000000000001','identity_updated',now() - interval '45 days');
insert into public.client_contact_events(
  id, organization_id, client_id, contact_id, actor_membership_id,
  event_type, created_at
) values (
  'e8810000-0000-4000-8000-000000000001','e8200000-0000-4000-8000-000000000002',
  'e8400000-0000-4000-8000-000000000001','e8700000-0000-4000-8000-000000000001',
  'e8300000-0000-4000-8000-000000000001','created',now() - interval '2 hours'
);
insert into public.client_location_events(
  id, organization_id, client_id, location_id, actor_membership_id,
  event_type, created_at
) values (
  'e8820000-0000-4000-8000-000000000001','e8200000-0000-4000-8000-000000000002',
  'e8400000-0000-4000-8000-000000000001','e8710000-0000-4000-8000-000000000001',
  'e8300000-0000-4000-8000-000000000001','created',now() - interval '3 hours'
);
insert into public.client_service_events(
  id, organization_id, client_service_id, actor_membership_id,
  event_type, created_at
) values (
  'e8830000-0000-4000-8000-000000000001','e8200000-0000-4000-8000-000000000002',
  'e8730000-0000-4000-8000-000000000001','e8320000-0000-4000-8000-000000000004',
  'activated',now() - interval '6 hours'
);
insert into public.client_request_events(
  id, organization_id, client_request_id, actor_membership_id,
  event_type, current_state, request_version, occurred_at
) values (
  'e8840000-0000-4000-8000-000000000001','e8200000-0000-4000-8000-000000000002',
  'e8770000-0000-4000-8000-000000000001','e8300000-0000-4000-8000-000000000001',
  'requested','requested',1,now() - interval '7 hours'
);

set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','e8100000-0000-4000-8000-000000000001',true);

select is((select count(*) from public.get_client_activity_timeline(
  'e8200000-0000-4000-8000-000000000002',
  'e8400000-0000-4000-8000-000000000001',30,50)),
  7::bigint, 'Owner sees all supported recent source families');
select is((select count(*) from public.get_client_activity_timeline(
  'e8200000-0000-4000-8000-000000000002',
  'e8400000-0000-4000-8000-000000000001',90,50)),
  8::bigint, '90-day window includes evidence older than 30 days');
select is((select context_label from public.get_client_activity_timeline(
  'e8200000-0000-4000-8000-000000000002',
  'e8400000-0000-4000-8000-000000000001',30,50)
  where activity_kind='client_request_created'),
  'Secret launch approval', 'direct Owner sees authorized Request detail');
select results_eq(
  $$select distinct actor_category from public.get_client_activity_timeline(
    'e8200000-0000-4000-8000-000000000002',
    'e8400000-0000-4000-8000-000000000001',30,50)
    order by actor_category$$,
  $$values ('atlas'::text),('client'::text),('provider'::text)$$,
  'actors are projected only to the closed coarse taxonomy'
);
select ok((select pg_catalog.bool_and(
  activity_key ~ '^act1_[0-9a-f]{64}$'
  and organization_timezone='America/New_York'
  and window_days=30 and evaluated_activity_count=7
  and not is_truncated and evaluation_complete
  and (destination_kind is null or (
    destination_kind='client_request'
    and destination_key ~ '^msp1_[0-9a-f]{64}$'
  ))
) from public.get_client_activity_timeline(
  'e8200000-0000-4000-8000-000000000002',
  'e8400000-0000-4000-8000-000000000001',30,50)),
  'rows expose only bounded opaque keys and complete Client-local metadata');
select ok(not exists(
  select 1 from public.get_client_activity_timeline(
    'e8200000-0000-4000-8000-000000000002',
    'e8400000-0000-4000-8000-000000000001',30,50) as activity
  where pg_catalog.row_to_json(activity)::text ~* 'e8[0-9a-f]{6}-'
    or pg_catalog.row_to_json(activity)::text ~* '(payload|operation_id|membership_id|organization_id|storage/)'
), 'raw identifiers, payloads, operation evidence, and storage facts are absent');
select ok((select is_truncated and not evaluation_complete
  and evaluated_activity_count=7
  from public.get_client_activity_timeline(
    'e8200000-0000-4000-8000-000000000002',
    'e8400000-0000-4000-8000-000000000001',30,1)),
  'limit truncation is explicit and prevents a completeness claim');
select ok((select activity_key is null and evaluated_activity_count=0
  and not is_truncated and evaluation_complete
  from public.get_client_activity_timeline(
    'e8200000-0000-4000-8000-000000000002',
    'e8400000-0000-4000-8000-000000000002',30,50)),
  'complete zero activity is represented by one metadata sentinel');

select set_config('request.jwt.claim.sub','e8100000-0000-4000-8000-000000000002',true);
select is((select count(*) from public.get_client_activity_timeline(
  'e8200000-0000-4000-8000-000000000002',
  'e8400000-0000-4000-8000-000000000001',30,50)),
  7::bigint, 'direct Administrator has the same authoritative read');

select set_config('request.jwt.claim.sub','e8100000-0000-4000-8000-000000000003',true);
select throws_ok($$select * from public.get_client_activity_timeline(
  'e8200000-0000-4000-8000-000000000002',
  'e8400000-0000-4000-8000-000000000001',30,50)$$,
  '42501','NOT_AUTHORIZED','direct Salesperson is denied');

select set_config('request.jwt.claim.sub','e8100000-0000-4000-8000-000000000004',true);
select is((select context_label from public.get_client_activity_timeline(
  'e8200000-0000-4000-8000-000000000002',
  'e8400000-0000-4000-8000-000000000001',30,50)
  where activity_kind='client_request_created'),
  'Restricted request', 'delegated restricted Request detail is redacted');
select is((select count(*) from public.get_client_activity_timeline(
  'e8200000-0000-4000-8000-000000000002',
  'e8400000-0000-4000-8000-000000000001',30,50)),
  7::bigint, 'delegated all-scope authority sees every supported family');

select set_config('request.jwt.claim.sub','e8100000-0000-4000-8000-000000000005',true);
select ok((select count(*)=6
  and pg_catalog.bool_and(activity_kind !~ '^client_request_')
  and pg_catalog.bool_or(activity_kind='client_service_activated')
  from public.get_client_activity_timeline(
    'e8200000-0000-4000-8000-000000000002',
    'e8400000-0000-4000-8000-000000000001',30,50)),
  'service_delivery without client_requests gates only Request evidence');

select set_config('request.jwt.claim.sub','e8100000-0000-4000-8000-000000000006',true);
select results_eq(
  $$select activity_kind from public.get_client_activity_timeline(
    'e8200000-0000-4000-8000-000000000002',
    'e8400000-0000-4000-8000-000000000001',30,50)
    order by activity_kind$$,
  $$values ('client_created'::text),('contact_created'::text),('location_created'::text)$$,
  'client_core alone gates both Service Delivery and Client Request sources'
);

select throws_ok($$select * from public.get_client_activity_timeline(
  'e8200000-0000-4000-8000-000000000001',
  'e8400000-0000-4000-8000-000000000001',30,50)$$,
  '42501','NOT_AUTHORIZED','browser-supplied Organization authority is rejected');
select throws_ok($$select * from public.get_client_activity_timeline(
  'e8200000-0000-4000-8000-000000000002',
  'e8400000-0000-4000-8000-000000000001',31,50)$$,
  '22023','CLIENT_ACTIVITY_INVALID_INPUT','window is closed to 30 or 90 days');
select throws_ok($$select * from public.get_client_activity_timeline(
  'e8200000-0000-4000-8000-000000000002',
  'e8400000-0000-4000-8000-000000000001',30,51)$$,
  '22023','CLIENT_ACTIVITY_INVALID_INPUT','limit cannot exceed 50');

reset role;
update public.managed_service_operator_assignments
set status='revoked', version=version+1,
  revoked_at=pg_catalog.transaction_timestamp()
where id='e8600000-0000-4000-8000-000000000006';
set local role authenticated;
select set_config('request.jwt.claim.sub','e8100000-0000-4000-8000-000000000006',true);
select throws_ok($$select * from public.get_client_activity_timeline(
  'e8200000-0000-4000-8000-000000000002',
  'e8400000-0000-4000-8000-000000000001',30,50)$$,
  '42501','NOT_AUTHORIZED','assignment revocation immediately blocks reads');

reset role;
update public.organizations set timezone_confirmed=false
where id='e8200000-0000-4000-8000-000000000002';
set local role authenticated;
select set_config('request.jwt.claim.sub','e8100000-0000-4000-8000-000000000001',true);
select ok((select activity_key is null and organization_timezone is null
  and evaluated_activity_count=0 and not evaluation_complete
  from public.get_client_activity_timeline(
    'e8200000-0000-4000-8000-000000000002',
    'e8400000-0000-4000-8000-000000000001',30,50)),
  'unconfirmed timezone emits incomplete metadata without a no-activity claim');

reset role;
select * from finish();
rollback;

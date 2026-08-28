begin;
create extension if not exists pgtap;
select no_plan();

select has_table('public', 'trusted_website_lead_source_events',
  'immutable trusted source events exist');
select has_table('public', 'trusted_website_lead_source_operations',
  'immutable trusted source operation evidence exists');
select has_table('public', 'trusted_website_lead_source_health',
  'private coarse source health exists');
select has_column('public', 'trusted_website_lead_sources', 'version',
  'trusted sources have optimistic versions');
select has_trigger('public', 'trusted_website_lead_source_events',
  'trusted_website_source_events_reject_mutation', 'source events reject mutation');
select has_trigger('public', 'trusted_website_lead_source_operations',
  'trusted_website_source_operations_reject_mutation', 'source operations reject mutation');

select table_privs_are('public', private_table, application_role, array[]::text[],
  application_role || ' has no direct privileges on ' || private_table)
from (values
  ('trusted_website_lead_source_events'),
  ('trusted_website_lead_source_operations'),
  ('trusted_website_lead_source_health')
) private_tables(private_table)
cross join (values ('anon'), ('authenticated'), ('service_role')) roles(application_role);
select policies_are('public', private_table, array[]::text[],
  private_table || ' has zero RLS policies')
from (values
  ('trusted_website_lead_source_events'),
  ('trusted_website_lead_source_operations'),
  ('trusted_website_lead_source_health')
) private_tables(private_table);

select function_privs_are(
  'public', function_name, argument_types, 'authenticated', array['EXECUTE'],
  function_name || ' is authenticated-only'
)
from (values
  ('get_trusted_website_source_target_candidates', array[]::text[]),
  ('get_trusted_website_source_client_candidates', array[]::text[]),
  ('get_trusted_website_source_workspace', array[]::text[]),
  ('configure_trusted_website_lead_source', array[
    'text','text','integer','text','text','text','text','text','text','text',
    'text','text','integer','integer','smallint','uuid'
  ]::text[])
) functions(function_name, argument_types);
select function_privs_are(
  'public', 'record_trusted_website_lead_source_failure', array['text','text'],
  'service_role', array['EXECUTE'], 'safe failure recording is service-role-only'
);
select ok(not pg_catalog.has_function_privilege(
  'authenticated', 'public.record_trusted_website_lead_source_failure(text,text)', 'EXECUTE'
), 'ordinary authenticated callers cannot write source health');
select ok(not pg_catalog.has_function_privilege(
  'authenticated', 'public.trusted_website_source_control_key(text,uuid,uuid,text)', 'EXECUTE'
), 'opaque source control key derivation is private');
select ok(not pg_catalog.has_function_privilege(
  'authenticated', 'public.trusted_website_source_routing_eligible(uuid,uuid,uuid,uuid)', 'EXECUTE'
), 'routing eligibility internals are private');

insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
values
  ('fa100000-0000-4000-8000-000000000001','platform@source.test','x','{}',now(),now()),
  ('fa100000-0000-4000-8000-000000000002','ordinary@source.test','x','{}',now(),now());
insert into public.organizations(id,name,timezone,timezone_confirmed,status)
values
  ('fa200000-0000-4000-8000-000000000001','304 Source Provider','America/New_York',true,'active'),
  ('fa200000-0000-4000-8000-000000000002','Fictional Source Client','America/New_York',true,'active'),
  ('fa200000-0000-4000-8000-000000000003','Other Fictional Client','America/Chicago',true,'active');
insert into public.profiles(id,display_name,normalized_email,active_organization_id,status)
values
  ('fa100000-0000-4000-8000-000000000001','Platform Source Operator','platform@source.test','fa200000-0000-4000-8000-000000000001','active'),
  ('fa100000-0000-4000-8000-000000000002','Ordinary Provider Owner','ordinary@source.test','fa200000-0000-4000-8000-000000000001','active');
insert into public.organization_memberships(id,organization_id,user_id,role,status)
values
  ('fa300000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000001','fa100000-0000-4000-8000-000000000001','owner','active'),
  ('fa300000-0000-4000-8000-000000000002','fa200000-0000-4000-8000-000000000002','fa100000-0000-4000-8000-000000000001','administrator','archived'),
  ('fa300000-0000-4000-8000-000000000003','fa200000-0000-4000-8000-000000000001','fa100000-0000-4000-8000-000000000002','owner','active'),
  ('fa300000-0000-4000-8000-000000000004','fa200000-0000-4000-8000-000000000003','fa100000-0000-4000-8000-000000000001','administrator','archived');
insert into public.platform_managed_client_provisioners(
  id,user_id,provider_organization_id,status
) values ('fa400000-0000-4000-8000-000000000001','fa100000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000001','active');
insert into public.managed_service_relationships(
  id,provider_organization_id,client_organization_id,scopes,status
) values
  ('fa500000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000002',array['sales']::public.managed_service_scope[],'active'),
  ('fa500000-0000-4000-8000-000000000002','fa200000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000003',array['sales']::public.managed_service_scope[],'active');
insert into public.managed_service_operator_assignments(
  id,relationship_id,provider_organization_id,client_organization_id,
  operator_user_id,provider_membership_id,execution_membership_id,
  effective_role,scopes,status
) values
  ('fa600000-0000-4000-8000-000000000001','fa500000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000002','fa100000-0000-4000-8000-000000000001','fa300000-0000-4000-8000-000000000001','fa300000-0000-4000-8000-000000000002','administrator',array['sales']::public.managed_service_scope[],'active'),
  ('fa600000-0000-4000-8000-000000000002','fa500000-0000-4000-8000-000000000002','fa200000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000003','fa100000-0000-4000-8000-000000000001','fa300000-0000-4000-8000-000000000001','fa300000-0000-4000-8000-000000000004','administrator',array['sales']::public.managed_service_scope[],'active');
insert into public.managed_client_provisionings(
  id,actor_user_id,provisioner_id,provider_organization_id,
  client_organization_id,relationship_id,assignment_id,
  organization_was_created,modules,initial_owner_normalized_email
) values
  ('fa700000-0000-4000-8000-000000000001','fa100000-0000-4000-8000-000000000001','fa400000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000002','fa500000-0000-4000-8000-000000000001','fa600000-0000-4000-8000-000000000001',true,array['atlas_core','sales']::public.managed_client_module[],'owner@source.test'),
  ('fa700000-0000-4000-8000-000000000002','fa100000-0000-4000-8000-000000000001','fa400000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000003','fa500000-0000-4000-8000-000000000002','fa600000-0000-4000-8000-000000000002',true,array['atlas_core','sales']::public.managed_client_module[],'owner@other-source.test');
insert into public.clients(id,organization_id,name,normalized_name,status)
values ('fa800000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000002','Fictional Client Record','fictional client record','active');

create temporary table source_test_keys(target_key text, client_key text, other_target_key text);
insert into source_test_keys values (
  public.trusted_website_source_control_key(
    'target','fa100000-0000-4000-8000-000000000001','fa600000-0000-4000-8000-000000000001',
    pg_catalog.jsonb_build_array(1,1,'active','active')::text
  ),
  public.trusted_website_source_control_key(
    'client','fa100000-0000-4000-8000-000000000001','fa800000-0000-4000-8000-000000000001','fa200000-0000-4000-8000-000000000002'
  ),
  public.trusted_website_source_control_key(
    'target','fa100000-0000-4000-8000-000000000001','fa600000-0000-4000-8000-000000000002',
    pg_catalog.jsonb_build_array(1,1,'active','active')::text
  )
);
create temporary table source_test_result(
  source_key text, source_label text, source_status text,
  verification_key_fingerprint text, source_version integer, replayed boolean
);
grant select on source_test_keys to authenticated;
grant select, insert on source_test_result to authenticated;

set local request.jwt.claim.sub = 'fa100000-0000-4000-8000-000000000002';
set local request.jwt.claim.role = 'authenticated';
set local role authenticated;
select throws_ok(
  $$select * from public.get_trusted_website_source_workspace()$$,
  '42501', 'NOT_AUTHORIZED',
  'an ordinary provider Owner cannot read trusted source provisioning'
);
select throws_ok(
  $$select * from public.configure_trusted_website_lead_source(
    'create',null,null,(select target_key from source_test_keys),null,
    'atlas-sites-studio','pilot-site','contact','Pilot contact',
    'atlas.website-lead.v1',encode(decode(repeat('11',32),'hex'),'base64'),
    'active',300,16384,1::smallint,'fa900000-0000-4000-8000-000000000001'
  )$$,
  '42501', 'NOT_AUTHORIZED',
  'ordinary Organization authority cannot provision a trusted source'
);
reset role;

set local request.jwt.claim.sub = 'fa100000-0000-4000-8000-000000000001';
set local request.jwt.claim.role = 'authenticated';
set local role authenticated;
select results_eq(
  $$select organization_name,routing_owner_name from public.get_trusted_website_source_target_candidates()
    where organization_name='Fictional Source Client'$$,
  $$values ('Fictional Source Client'::text,'Platform Source Operator'::text)$$,
  'platform authority sees only safe eligible target context'
);
select ok(
  (select bool_and(target_key ~ '^tsp1_[0-9a-f]{64}$')
   from public.get_trusted_website_source_target_candidates()),
  'target candidates use opaque actor-bound keys'
);
select is(
  (select count(*)::integer from public.get_trusted_website_source_client_candidates()),
  1, 'active optional Client records are projected'
);
select throws_ok(
  $$select * from public.configure_trusted_website_lead_source(
    'create',null,null,(select target_key from source_test_keys),null,
    'atlas-sites-studio','bad-key-site',null,'Bad key',
    'atlas.website-lead.v1','bm90LTMyLWJ5dGVz','active',300,16384,1::smallint,
    'fa900000-0000-4000-8000-000000000002'::uuid
  )$$,
  '22023', 'TRUSTED_SOURCE_CONFIGURATION_INVALID',
  'non-canonical public key material is rejected before mutation'
);
insert into source_test_result
select * from public.configure_trusted_website_lead_source(
  'create',null,null,(select target_key from source_test_keys),
  (select client_key from source_test_keys),
  'atlas-sites-studio','pilot-site','contact','Pilot contact',
  'atlas.website-lead.v1',encode(decode(repeat('11',32),'hex'),'base64'),
  'active',300,16384,1::smallint,'fa900000-0000-4000-8000-000000000003'
);
reset role;

create temporary table source_runtime_key as
select source_key from public.trusted_website_lead_sources;
grant select on source_runtime_key to service_role;

select matches((select source_key from source_test_result), '^wli1_[0-9a-f]{64}$',
  'first creation returns one generated source identifier');
select is((select pg_catalog.length(source_key) from source_test_result), 69,
  'generated source identifier has the exact public contract length');
select is((select count(*)::integer from public.trusted_website_lead_sources), 1,
  'one trusted source is created');
select is((select count(*)::integer from public.trusted_website_lead_source_events), 1,
  'one immutable creation event is recorded');
select is((select count(*)::integer from public.trusted_website_lead_source_operations), 1,
  'one immutable operation is recorded');
select is((select client_id from public.trusted_website_lead_sources),
  'fa800000-0000-4000-8000-000000000001'::uuid,
  'optional Client target is resolved authoritatively');
select is((select pg_catalog.octet_length(verification_public_key) from public.trusted_website_lead_sources),
  32, 'only the raw Ed25519 public verification key is stored');
select ok((select result_snapshot::text not like '%wli1_%'
  from public.trusted_website_lead_source_operations),
  'operation replay evidence never stores the issued source key');

truncate source_test_result;
set local role authenticated;
insert into source_test_result
select * from public.configure_trusted_website_lead_source(
  'create',null,null,(select target_key from source_test_keys),
  (select client_key from source_test_keys),
  'atlas-sites-studio','pilot-site','contact','Pilot contact',
  'atlas.website-lead.v1',encode(decode(repeat('11',32),'hex'),'base64'),
  'active',300,16384,1::smallint,'fa900000-0000-4000-8000-000000000003'
);
reset role;
select is((select source_key from source_test_result), null,
  'exact replay does not re-expose the source key');
select is((select replayed from source_test_result), true,
  'exact replay returns the established result');
select is((select count(*)::integer from public.trusted_website_lead_sources), 1,
  'exact replay does not duplicate the source');

set local role authenticated;
select throws_ok(
  $$select * from public.configure_trusted_website_lead_source(
    'create',null,null,(select target_key from source_test_keys),null,
    'atlas-sites-studio','changed-site',null,'Changed replay',
    'atlas.website-lead.v1',encode(decode(repeat('11',32),'hex'),'base64'),
    'active',300,16384,1::smallint,'fa900000-0000-4000-8000-000000000003'
  )$$,
  '23505','TRUSTED_SOURCE_OPERATION_CONFLICT','changed operation replay conflicts'
);
reset role;

create temporary table source_control as
select source_control_key, source_version
from public.get_trusted_website_source_workspace();
grant select on source_control to authenticated;
set local role authenticated;
select lives_ok(
  $$select * from public.configure_trusted_website_lead_source(
    'update',(select source_control_key from source_control),
    (select source_version from source_control),(select target_key from source_test_keys),
    null,'atlas-sites-studio','pilot-site','contact','Pilot contact rotated',
    'atlas.website-lead.v1',encode(decode(repeat('22',32),'hex'),'base64'),
    'inactive',300,16384,2::smallint,'fa900000-0000-4000-8000-000000000004'
  )$$,
  'the platform actor can atomically rotate and deactivate a source'
);
reset role;
select results_eq(
  $$select status,version,follow_up_days from public.trusted_website_lead_sources$$,
  $$values ('inactive'::text,2,2::smallint)$$,
  'rotation updates bounded source configuration and version'
);
select results_eq(
  $$select event_type from public.trusted_website_lead_source_events order by source_version$$,
  $$values ('created'::text),('verification_key_rotated'::text)$$,
  'source creation and key rotation are immutable events'
);

create temporary table source_control_v2 as
select source_control_key,source_version from public.get_trusted_website_source_workspace();
grant select on source_control_v2 to authenticated;
set local role authenticated;
select throws_ok(
  $$select * from public.configure_trusted_website_lead_source(
    'update',(select source_control_key from source_control_v2),2,
    (select other_target_key from source_test_keys),null,
    'atlas-sites-studio','pilot-site','contact','Retarget attempt',
    'atlas.website-lead.v1',encode(decode(repeat('22',32),'hex'),'base64'),
    'inactive',300,16384,2::smallint,'fa900000-0000-4000-8000-000000000007'
  )$$,
  '42501','TRUSTED_SOURCE_TARGET_IMMUTABLE',
  'an existing source cannot be moved to another Organization'
);
reset role;

set local role authenticated;
select throws_ok(
  $$select * from public.configure_trusted_website_lead_source(
    'update',(select source_control_key from source_control),1,
    (select target_key from source_test_keys),null,'atlas-sites-studio','pilot-site','contact',
    'Stale','atlas.website-lead.v1',encode(decode(repeat('22',32),'hex'),'base64'),
    'inactive',300,16384,2::smallint,'fa900000-0000-4000-8000-000000000005'
  )$$,
  '40001','TRUSTED_SOURCE_CONFIGURATION_STALE','stale source version fails closed'
);
reset role;

set local role service_role;
select is_empty(
  $$select * from public.get_trusted_website_lead_source_verification(
    (select source_key from source_runtime_key)
  )$$,
  'inactive source is unavailable to the intake verifier'
);
select lives_ok(
  $$select public.record_trusted_website_lead_source_failure(
    (select source_key from source_runtime_key),'invalid_payload'
  )$$,
  'service role records only a coarse safe failure category'
);
reset role;
select is((select last_safe_failure_category from public.trusted_website_lead_source_health),
  'invalid_payload','coarse source health contains no request or key material');

select throws_ok(
  $$update public.trusted_website_lead_source_events set event_type='deactivated'$$,
  '55000','TRUSTED_SOURCE_INVARIANT_FAILURE','source events are immutable'
);
select throws_ok(
  $$delete from public.trusted_website_lead_source_operations$$,
  '55000','TRUSTED_SOURCE_INVARIANT_FAILURE','source operations are immutable'
);

update public.managed_service_operator_assignments
set status='revoked', version=version+1, revoked_at=now()
where id='fa600000-0000-4000-8000-000000000001';
set local role authenticated;
select lives_ok(
  $$select * from public.configure_trusted_website_lead_source(
    'create',null,null,(select target_key from source_test_keys),
    (select client_key from source_test_keys),
    'atlas-sites-studio','pilot-site','contact','Pilot contact',
    'atlas.website-lead.v1',encode(decode(repeat('11',32),'hex'),'base64'),
    'active',300,16384,1::smallint,'fa900000-0000-4000-8000-000000000003'
  )$$,
  'exact operation replay survives later routing revocation'
);
select is(
  (select routing_owner_eligible from public.get_trusted_website_source_workspace()),
  false, 'stale routing owner is reported factually'
);
select throws_ok(
  $$select * from public.configure_trusted_website_lead_source(
    'create',null,null,(select target_key from source_test_keys),null,
    'atlas-sites-studio','second-site',null,'Stale route',
    'atlas.website-lead.v1',encode(decode(repeat('33',32),'hex'),'base64'),
    'active',300,16384,1::smallint,'fa900000-0000-4000-8000-000000000006'
  )$$,
  '40001','TRUSTED_SOURCE_ROUTING_STALE','stale routing owner creates no source'
);
reset role;
select is((select count(*)::integer from public.trusted_website_lead_sources),1,
  'failed stale routing leaves no partial source');

select * from finish();
rollback;

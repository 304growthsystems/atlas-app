begin;
create extension if not exists pgtap;
select no_plan();

select has_function('public', 'get_controlled_pilot_readiness', array[]::text[],
  'controlled pilot readiness projection exists');
select function_privs_are(
  'public', 'get_controlled_pilot_readiness', array[]::text[],
  'authenticated', array['EXECUTE'], 'readiness is authenticated-only'
);
select ok(not pg_catalog.has_function_privilege(
  'anon', 'public.get_controlled_pilot_readiness()', 'EXECUTE'
), 'anonymous callers cannot read readiness');
select ok(not pg_catalog.has_function_privilege(
  'authenticated', 'public.controlled_pilot_readiness_key(uuid,uuid,text)', 'EXECUTE'
), 'opaque readiness key derivation remains private');
select volatility_is('public', 'get_controlled_pilot_readiness', array[]::text[], 's',
  'readiness is read-only stable projection');
select hasnt_table('public', 'controlled_pilot_readiness',
  'readiness is not maintained as checklist state');

insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
values
  ('fb100000-0000-4000-8000-000000000001','platform@pilot-readiness.test','x','{}',now(),now()),
  ('fb100000-0000-4000-8000-000000000002','ordinary@pilot-readiness.test','x','{}',now(),now()),
  ('fb100000-0000-4000-8000-000000000003','owner@pilot-readiness.test','x','{}',now(),now());
insert into public.organizations(id,name,timezone,timezone_confirmed,status)
values
  ('fb200000-0000-4000-8000-000000000001','304 Pilot Provider','America/New_York',true,'active'),
  ('fb200000-0000-4000-8000-000000000002','Fictional Pilot Client','America/Chicago',true,'active');
insert into public.profiles(id,display_name,normalized_email,active_organization_id,status)
values
  ('fb100000-0000-4000-8000-000000000001','Platform Pilot Operator','platform@pilot-readiness.test','fb200000-0000-4000-8000-000000000001','active'),
  ('fb100000-0000-4000-8000-000000000002','Ordinary Provider Owner','ordinary@pilot-readiness.test','fb200000-0000-4000-8000-000000000001','active'),
  ('fb100000-0000-4000-8000-000000000003','Fictional Client Owner','owner@pilot-readiness.test','fb200000-0000-4000-8000-000000000002','active');
insert into public.organization_memberships(id,organization_id,user_id,role,status)
values
  ('fb300000-0000-4000-8000-000000000001','fb200000-0000-4000-8000-000000000001','fb100000-0000-4000-8000-000000000001','owner','active'),
  ('fb300000-0000-4000-8000-000000000002','fb200000-0000-4000-8000-000000000001','fb100000-0000-4000-8000-000000000002','owner','active'),
  ('fb300000-0000-4000-8000-000000000003','fb200000-0000-4000-8000-000000000002','fb100000-0000-4000-8000-000000000001','administrator','archived'),
  ('fb300000-0000-4000-8000-000000000004','fb200000-0000-4000-8000-000000000002','fb100000-0000-4000-8000-000000000003','owner','active');
insert into public.platform_managed_client_provisioners(
  id,user_id,provider_organization_id,status
) values ('fb400000-0000-4000-8000-000000000001','fb100000-0000-4000-8000-000000000001','fb200000-0000-4000-8000-000000000001','active');
insert into public.managed_service_relationships(
  id,provider_organization_id,client_organization_id,scopes,status
) values ('fb500000-0000-4000-8000-000000000001','fb200000-0000-4000-8000-000000000001','fb200000-0000-4000-8000-000000000002',array['client_core']::public.managed_service_scope[],'active');
insert into public.managed_service_operator_assignments(
  id,relationship_id,provider_organization_id,client_organization_id,
  operator_user_id,provider_membership_id,execution_membership_id,
  effective_role,scopes,status
) values (
  'fb600000-0000-4000-8000-000000000001','fb500000-0000-4000-8000-000000000001',
  'fb200000-0000-4000-8000-000000000001','fb200000-0000-4000-8000-000000000002',
  'fb100000-0000-4000-8000-000000000001','fb300000-0000-4000-8000-000000000001',
  'fb300000-0000-4000-8000-000000000003','administrator',
  array['client_core']::public.managed_service_scope[],'active'
);
insert into public.managed_client_provisionings(
  id,actor_user_id,provisioner_id,provider_organization_id,
  client_organization_id,relationship_id,assignment_id,
  organization_was_created,modules,initial_owner_normalized_email
) values (
  'fb700000-0000-4000-8000-000000000001','fb100000-0000-4000-8000-000000000001',
  'fb400000-0000-4000-8000-000000000001','fb200000-0000-4000-8000-000000000001',
  'fb200000-0000-4000-8000-000000000002','fb500000-0000-4000-8000-000000000001',
  'fb600000-0000-4000-8000-000000000001',true,
  array['atlas_core']::public.managed_client_module[],'owner@pilot-readiness.test'
);

set local request.jwt.claim.sub = 'fb100000-0000-4000-8000-000000000002';
set local request.jwt.claim.role = 'authenticated';
set local role authenticated;
select throws_ok(
  $$select * from public.get_controlled_pilot_readiness()$$,
  '42501', 'NOT_AUTHORIZED',
  'ordinary provider Owner cannot inspect platform pilot readiness'
);
reset role;

set local request.jwt.claim.sub = 'fb100000-0000-4000-8000-000000000001';
set local role authenticated;
select is((select count(*)::integer from public.get_controlled_pilot_readiness()), 1,
  'one row is derived for the one provisioned managed Client');
select is((select local_pilot_state from public.get_controlled_pilot_readiness()), 'blocked',
  'missing initial Owner invitation blocks local readiness');
select is((select fact->>'state' from public.get_controlled_pilot_readiness(),
  lateral pg_catalog.jsonb_array_elements(facts) fact where fact->>'code'='owner_access'),
  'blocked', 'Owner access blocker is explicit');
select is((select count(*)::integer from public.get_controlled_pilot_readiness(),
  lateral pg_catalog.jsonb_array_elements(facts) fact where fact->>'state'='not_required'),
  4, 'unselected Service, Sales, trusted intake, and Reporting modules are not required');
select is((select hosted_preview_state from public.get_controlled_pilot_readiness()),
  'not_established', 'hosted preview never inherits local readiness');
select is((select production_state from public.get_controlled_pilot_readiness()),
  'configuration_incomplete', 'production configuration fails closed');
reset role;

insert into public.client_access_invitations(
  id,provisioning_id,organization_id,provider_organization_id,
  issued_by_user_id,provisioner_id,invited_role,invited_normalized_email,
  acceptance_secret_sha256_checksum,status,issued_at,expires_at,
  accepted_at,accepted_by_user_id
) values (
  'fb800000-0000-4000-8000-000000000001','fb700000-0000-4000-8000-000000000001',
  'fb200000-0000-4000-8000-000000000002','fb200000-0000-4000-8000-000000000001',
  'fb100000-0000-4000-8000-000000000001','fb400000-0000-4000-8000-000000000001',
  'owner','owner@pilot-readiness.test',repeat('a',64),'accepted',
  now() - interval '1 hour',now() + interval '6 days',now(),
  'fb100000-0000-4000-8000-000000000003'
);

set local role authenticated;
select is((select local_pilot_state from public.get_controlled_pilot_readiness()), 'ready',
  'accepted active Owner access completes the atlas-core-only local pilot');
select is((select count(*)::integer from public.get_controlled_pilot_readiness(),
  lateral pg_catalog.jsonb_array_elements(facts) fact where fact->>'state'='blocked'),
  0, 'a ready local pilot has no blocked facts');
select is((select pg_catalog.jsonb_array_length(facts) from public.get_controlled_pilot_readiness()),
  9, 'all nine readiness facts are returned');
select matches((select readiness_key from public.get_controlled_pilot_readiness()),
  '^cpr1_[0-9a-f]{64}$', 'readiness uses an opaque actor-bound key');
select ok((select facts::text not like '%fb200000-%'
  from public.get_controlled_pilot_readiness()),
  'facts expose no internal Organization identifier');
reset role;

update public.organizations set timezone_confirmed = false
where id = 'fb200000-0000-4000-8000-000000000002';
set local role authenticated;
select is((select local_pilot_state from public.get_controlled_pilot_readiness()), 'blocked',
  'unconfirmed timezone immediately blocks readiness without checklist mutation');
select is((select fact->>'detail' from public.get_controlled_pilot_readiness(),
  lateral pg_catalog.jsonb_array_elements(facts) fact where fact->>'code'='organization'),
  'Confirm a valid Organization timezone.', 'timezone blocker has a safe repair reason');
select is((select fact->>'destination' from public.get_controlled_pilot_readiness(),
  lateral pg_catalog.jsonb_array_elements(facts) fact where fact->>'code'='organization'),
  '/managed-clients', 'timezone blocker stays in platform-authorized context');
reset role;

select * from finish();
rollback;

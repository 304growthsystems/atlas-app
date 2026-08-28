begin;
create extension if not exists pgtap;
select no_plan();

select has_type('public', 'client_access_invitation_status', 'invitation status enum exists');
select enum_has_labels(
  'public', 'client_access_invitation_status', array['pending', 'accepted', 'revoked'],
  'invitation state is one-time and terminal'
);
select has_table('public', 'client_access_invitations', 'private invitation records exist');
select has_table('public', 'client_access_invitation_events', 'immutable invitation events exist');
select has_table('public', 'client_access_invitation_issue_operations', 'issuance replay evidence exists');
select has_table('public', 'client_access_invitation_accept_operations', 'acceptance replay evidence exists');
select has_table('public', 'client_access_invitation_revoke_operations', 'revocation replay evidence exists');

select table_privs_are(
  'public', private_table, application_role, array[]::text[],
  application_role || ' has no direct privileges on ' || private_table
)
from (values
  ('client_access_invitations'),
  ('client_access_invitation_events'),
  ('client_access_invitation_issue_operations'),
  ('client_access_invitation_accept_operations'),
  ('client_access_invitation_revoke_operations')
) private_tables(private_table)
cross join (values ('anon'), ('authenticated'), ('service_role')) application_roles(application_role);

select policies_are('public', private_table, array[]::text[],
  private_table || ' has zero RLS policies')
from (values
  ('client_access_invitations'),
  ('client_access_invitation_events'),
  ('client_access_invitation_issue_operations'),
  ('client_access_invitation_accept_operations'),
  ('client_access_invitation_revoke_operations')
) private_tables(private_table);

select function_privs_are(
  'public', function_name, argument_types, 'authenticated', array['EXECUTE'],
  function_name || ' is authenticated-only'
)
from (values
  ('get_initial_client_access_invitation_candidates', array[]::text[]),
  ('get_initial_client_access_invitations', array[]::text[]),
  ('issue_initial_client_access_invitation', array['text','organization_role','text','integer','uuid']::text[]),
  ('revoke_initial_client_access_invitation', array['text','bigint','uuid']::text[]),
  ('get_initial_client_access_invitation_preview', array['text']::text[]),
  ('accept_initial_client_access_invitation', array['text','text','bigint','uuid']::text[])
) functions(function_name, argument_types);
select ok(not pg_catalog.has_function_privilege(
  'authenticated', 'public.client_access_invitation_key(text,uuid,uuid,text)', 'EXECUTE'
), 'invitation key derivation is private');
select is(
  (select count(*)::integer from information_schema.columns
   where table_schema = 'public' and table_name = 'client_access_invitations'
     and column_name in ('acceptance_secret', 'token', 'invitation_token')),
  0, 'no plaintext secret column exists'
);
select is(
  pg_catalog.pg_get_function_identity_arguments('public.accept_initial_client_access_invitation'::regproc),
  'p_acceptance_secret text, p_invitation_key text, p_expected_version bigint, p_operation_id uuid',
  'acceptance has no Organization or role chooser argument'
);

insert into auth.users(id, email, encrypted_password, raw_user_meta_data, created_at, updated_at)
values
  ('81000000-0000-4000-8000-000000000001', 'platform@invitation.test', 'x', '{}', now(), now()),
  ('81000000-0000-4000-8000-000000000002', 'ordinary@invitation.test', 'x', '{}', now(), now()),
  ('81000000-0000-4000-8000-000000000003', 'owner.success@invitation.test', 'x', '{"display_name":"Fictional Owner"}', now(), now()),
  ('81000000-0000-4000-8000-000000000004', 'wrong@invitation.test', 'x', '{}', now(), now()),
  ('81000000-0000-4000-8000-000000000005', 'admin.success@invitation.test', 'x', '{}', now(), now()),
  ('81000000-0000-4000-8000-000000000006', 'owner.expired@invitation.test', 'x', '{}', now(), now()),
  ('81000000-0000-4000-8000-000000000007', 'owner.revoked@invitation.test', 'x', '{}', now(), now()),
  ('81000000-0000-4000-8000-000000000008', 'owner.inactive@invitation.test', 'x', '{}', now(), now()),
  ('81000000-0000-4000-8000-000000000009', 'owner.conflict@invitation.test', 'x', '{}', now(), now());
insert into public.organizations(id, name, timezone, timezone_confirmed, status)
values ('82000000-0000-4000-8000-000000000001', 'Fictional 304 Provider', 'America/New_York', true, 'active');
insert into public.profiles(id, display_name, normalized_email, active_organization_id, status)
values
  ('81000000-0000-4000-8000-000000000001', 'Platform Issuer', 'platform@invitation.test', '82000000-0000-4000-8000-000000000001', 'active'),
  ('81000000-0000-4000-8000-000000000002', 'Ordinary Owner', 'ordinary@invitation.test', '82000000-0000-4000-8000-000000000001', 'active');
insert into public.organization_memberships(id, organization_id, user_id, role, status)
values
  ('83000000-0000-4000-8000-000000000001', '82000000-0000-4000-8000-000000000001', '81000000-0000-4000-8000-000000000001', 'owner', 'active'),
  ('83000000-0000-4000-8000-000000000002', '82000000-0000-4000-8000-000000000001', '81000000-0000-4000-8000-000000000002', 'owner', 'active');
insert into public.platform_managed_client_provisioners(
  id, user_id, provider_organization_id, status
) values (
  '84000000-0000-4000-8000-000000000001',
  '81000000-0000-4000-8000-000000000001',
  '82000000-0000-4000-8000-000000000001', 'active'
);

create temporary table invitation_test_clients(
  scenario text primary key, client_key text, organization_name text, owner_email text
);
grant select, insert on invitation_test_clients to authenticated;
create temporary table invitation_test_operator_key as
select public.managed_client_provisioning_key(
  'provider-operator', '81000000-0000-4000-8000-000000000001',
  '83000000-0000-4000-8000-000000000001', '84000000-0000-4000-8000-000000000001'
) operator_key;
grant select on invitation_test_operator_key to authenticated;

set local request.jwt.claim.sub = '81000000-0000-4000-8000-000000000002';
set local request.jwt.claim.role = 'authenticated';
set local role authenticated;
select throws_ok(
  $$select * from public.get_initial_client_access_invitation_candidates()$$,
  '42501', 'NOT_AUTHORIZED',
  'ordinary provider Owner cannot inspect invitation candidates'
);
select throws_ok(
  format($sql$select * from public.issue_initial_client_access_invitation(
    %L, 'owner', 'owner.success@invitation.test', 168,
    '85000000-0000-4000-8000-000000000001'
  )$sql$, 'mcp1_' || repeat('a', 64)),
  '42501', 'NOT_AUTHORIZED',
  'ordinary provider Owner cannot issue initial access'
);
reset role;

set local request.jwt.claim.sub = '81000000-0000-4000-8000-000000000001';
set local request.jwt.claim.role = 'authenticated';
set local role authenticated;
insert into invitation_test_clients
select 'success', client_key, client_name, 'owner.success@invitation.test'
from public.provision_managed_client(
  'create', null, 'Fictional Success Client', 'America/New_York',
  array['atlas_core','client_operations','sales','client_requests','reporting']::public.managed_client_module[],
  array['client_core','service_delivery','sales','client_requests','reporting']::public.managed_service_scope[],
  (select operator_key from invitation_test_operator_key), 'administrator',
  array['client_core','service_delivery','sales','client_requests','reporting']::public.managed_service_scope[],
  'owner.success@invitation.test', '85000000-0000-4000-8000-000000000011'
);
insert into invitation_test_clients
select 'expired', client_key, client_name, 'owner.expired@invitation.test'
from public.provision_managed_client(
  'create', null, 'Fictional Expired Client', 'America/New_York',
  array['atlas_core']::public.managed_client_module[], array['client_core']::public.managed_service_scope[],
  (select operator_key from invitation_test_operator_key),
  'administrator', array['client_core']::public.managed_service_scope[],
  'owner.expired@invitation.test', '85000000-0000-4000-8000-000000000012'
);
insert into invitation_test_clients
select 'revoked', client_key, client_name, 'owner.revoked@invitation.test'
from public.provision_managed_client(
  'create', null, 'Fictional Revoked Client', 'America/New_York',
  array['atlas_core']::public.managed_client_module[], array['client_core']::public.managed_service_scope[],
  (select operator_key from invitation_test_operator_key),
  'administrator', array['client_core']::public.managed_service_scope[],
  'owner.revoked@invitation.test', '85000000-0000-4000-8000-000000000013'
);
insert into invitation_test_clients
select 'inactive', client_key, client_name, 'owner.inactive@invitation.test'
from public.provision_managed_client(
  'create', null, 'Fictional Inactive Client', 'America/New_York',
  array['atlas_core']::public.managed_client_module[], array['client_core']::public.managed_service_scope[],
  (select operator_key from invitation_test_operator_key),
  'administrator', array['client_core']::public.managed_service_scope[],
  'owner.inactive@invitation.test', '85000000-0000-4000-8000-000000000014'
);
insert into invitation_test_clients
select 'conflict', client_key, client_name, 'owner.conflict@invitation.test'
from public.provision_managed_client(
  'create', null, 'Fictional Conflict Client', 'America/New_York',
  array['atlas_core']::public.managed_client_module[], array['client_core']::public.managed_service_scope[],
  (select operator_key from invitation_test_operator_key),
  'administrator', array['client_core']::public.managed_service_scope[],
  'owner.conflict@invitation.test', '85000000-0000-4000-8000-000000000015'
);

select is((select count(*)::integer from public.get_initial_client_access_invitation_candidates()), 5,
  'issuer sees only its five active managed Client provisioning candidates');
select ok((select bool_and(client_key ~ '^mcp1_[0-9a-f]{64}$')
  from public.get_initial_client_access_invitation_candidates()), 'candidate projection uses opaque keys');

create temporary table invitation_test_results(
  scenario text primary key, invitation_key text, organization_name text,
  invited_role public.organization_role, expires_at timestamptz,
  acceptance_path text, replayed boolean
);
grant select on invitation_test_results to authenticated;
insert into invitation_test_results
select 'success', issued.* from public.issue_initial_client_access_invitation(
  (select client_key from invitation_test_clients where scenario='success'),
  'owner', 'OWNER.SUCCESS@INVITATION.TEST', 168,
  '86000000-0000-4000-8000-000000000001'
) issued;
reset role;
select matches((select acceptance_path from invitation_test_results where scenario='success'),
  '^/invitations/aci1_[0-9a-f]{64}$', 'first issuance returns one opaque acceptance path');
select ok((select acceptance_path from invitation_test_results where scenario='success') !~ '82000000-',
  'the invite URL contains no Organization UUID');
select is((select invited_normalized_email from public.client_access_invitations limit 1),
  'owner.success@invitation.test', 'invited email is normalized authoritatively');
select ok((select acceptance_secret_sha256_checksum ~ '^[0-9a-f]{64}$'
  from public.client_access_invitations limit 1), 'only a SHA-256 checksum is retained');
select ok((select result_snapshot::text from public.client_access_invitation_issue_operations limit 1) !~ 'aci1_',
  'issuance replay evidence contains no acceptance secret');

set local request.jwt.claim.sub = '81000000-0000-4000-8000-000000000001';
set local request.jwt.claim.role = 'authenticated';
set local role authenticated;
select results_eq(
  $$select acceptance_path, replayed from public.issue_initial_client_access_invitation(
    (select client_key from invitation_test_clients where scenario='success'),
    'owner', 'OWNER.SUCCESS@INVITATION.TEST', 168,
    '86000000-0000-4000-8000-000000000001'
  )$$,
  $$values (null::text, true)$$,
  'exact issuance replay returns success without exposing the secret again'
);
select throws_ok(
  $$select * from public.issue_initial_client_access_invitation(
    (select client_key from invitation_test_clients where scenario='success'),
    'administrator', 'admin.success@invitation.test', 168,
    '86000000-0000-4000-8000-000000000001'
  )$$,
  '23505', 'CLIENT_ACCESS_INVITATION_OPERATION_CONFLICT',
  'changed role on issuance replay conflicts'
);
select throws_ok(
  $$select * from public.issue_initial_client_access_invitation(
    (select client_key from invitation_test_clients where scenario='success'),
    'owner', 'changed@invitation.test', 168,
    '86000000-0000-4000-8000-000000000099'
  )$$,
  '42501', 'CLIENT_ACCESS_INVITATION_IDENTITY_CONFLICT',
  'prepared Owner identity cannot be changed'
);
reset role;

set local request.jwt.claim.sub = '81000000-0000-4000-8000-000000000004';
set local request.jwt.claim.role = 'authenticated';
set local role authenticated;
select throws_ok(
  $$select * from public.get_initial_client_access_invitation_preview(
    substring((select acceptance_path from invitation_test_results where scenario='success') from 14)
  )$$,
  '42501', 'CLIENT_ACCESS_INVITATION_UNAVAILABLE',
  'wrong email identity receives only the coarse unavailable result'
);
reset role;

set local request.jwt.claim.sub = '81000000-0000-4000-8000-000000000003';
set local request.jwt.claim.role = 'authenticated';
set local role authenticated;
create temporary table invitation_success_preview as
select * from public.get_initial_client_access_invitation_preview(
  substring((select acceptance_path from invitation_test_results where scenario='success') from 14)
);
grant select on invitation_success_preview to authenticated;
select results_eq(
  $$select organization_name, invited_role::text, version from invitation_success_preview$$,
  $$values ('Fictional Success Client'::text, 'owner'::text, 1::bigint)$$,
  'matching identity sees only safe Organization, fixed role, and expected state'
);
select lives_ok(
  $$select * from public.accept_initial_client_access_invitation(
    substring((select acceptance_path from invitation_test_results where scenario='success') from 14),
    (select invitation_key from invitation_success_preview), 1,
    '87000000-0000-4000-8000-000000000001'
  )$$,
  'matching identity accepts once atomically'
);
reset role;

select results_eq(
  $$select membership.role::text, membership.status::text
    from public.organization_memberships membership
    join public.organizations organization on organization.id=membership.organization_id
    where membership.user_id='81000000-0000-4000-8000-000000000003'
      and organization.name='Fictional Success Client'$$,
  $$values ('owner'::text, 'active'::text)$$,
  'acceptance creates exactly the fixed active Membership'
);
select results_eq(
  $$select profile.status::text, organization.name
    from public.profiles profile join public.organizations organization
      on organization.id=profile.active_organization_id
    where profile.id='81000000-0000-4000-8000-000000000003'$$,
  $$values ('active'::text, 'Fictional Success Client'::text)$$,
  'acceptance creates the active Profile and selects the invited Organization'
);
select is((select count(*)::integer from public.client_access_invitation_events
  where action in ('issued','accepted')), 2, 'issuance and acceptance events are immutable evidence');
select is((select count(*)::integer from public.client_access_invitation_accept_operations), 1,
  'one acceptance operation is retained');

set local request.jwt.claim.sub = '81000000-0000-4000-8000-000000000003';
set local request.jwt.claim.role = 'authenticated';
set local role authenticated;
select results_eq(
  $$select organization_name, accepted_role::text, start_path, replayed
    from public.accept_initial_client_access_invitation(
      substring((select acceptance_path from invitation_test_results where scenario='success') from 14),
      (select invitation_key from invitation_success_preview), 1,
      '87000000-0000-4000-8000-000000000001'
    )$$,
  $$values ('Fictional Success Client'::text, 'owner'::text, '/client-home'::text, true)$$,
  'exact acceptance replay returns the established safe result'
);
select throws_ok(
  $$select * from public.accept_initial_client_access_invitation(
    substring((select acceptance_path from invitation_test_results where scenario='success') from 14),
    (select invitation_key from invitation_success_preview), 2,
    '87000000-0000-4000-8000-000000000001'
  )$$,
  '23505', 'CLIENT_ACCESS_INVITATION_OPERATION_CONFLICT',
  'changed acceptance replay conflicts'
);
select throws_ok(
  $$select * from public.accept_initial_client_access_invitation(
    substring((select acceptance_path from invitation_test_results where scenario='success') from 14),
    (select invitation_key from invitation_success_preview), 1,
    '87000000-0000-4000-8000-000000000002'
  )$$,
  '42501', 'CLIENT_ACCESS_INVITATION_UNAVAILABLE',
  'a used token cannot create another acceptance operation'
);
reset role;

-- Optional initial Administrator remains fixed by its own invitation.
set local request.jwt.claim.sub = '81000000-0000-4000-8000-000000000001';
set local request.jwt.claim.role = 'authenticated';
set local role authenticated;
insert into invitation_test_results
select 'administrator', issued.* from public.issue_initial_client_access_invitation(
  (select client_key from invitation_test_clients where scenario='success'),
  'administrator', 'ADMIN.SUCCESS@INVITATION.TEST', 24,
  '86000000-0000-4000-8000-000000000002'
) issued;
reset role;
set local request.jwt.claim.sub = '81000000-0000-4000-8000-000000000005';
set local request.jwt.claim.role = 'authenticated';
set local role authenticated;
select results_eq(
  $$select organization_name, invited_role::text
    from public.get_initial_client_access_invitation_preview(
      substring((select acceptance_path from invitation_test_results where scenario='administrator') from 14)
    )$$,
  $$values ('Fictional Success Client'::text, 'administrator'::text)$$,
  'optional Administrator invitation fixes its exact role and Organization'
);
reset role;

-- Expired secrets fail before any membership is created.
insert into public.client_access_invitations(
  provisioning_id, organization_id, provider_organization_id, issued_by_user_id,
  provisioner_id, invited_role, invited_normalized_email,
  acceptance_secret_sha256_checksum, issued_at, expires_at
)
select provisioning.id, provisioning.client_organization_id, provisioning.provider_organization_id,
  provisioning.actor_user_id, provisioning.provisioner_id, 'owner',
  'owner.expired@invitation.test',
  pg_catalog.encode(extensions.digest(pg_catalog.convert_to('aci1_' || repeat('d',64),'UTF8'),'sha256'),'hex'),
  pg_catalog.transaction_timestamp() - interval '2 hours',
  pg_catalog.transaction_timestamp() - interval '1 hour'
from public.managed_client_provisionings provisioning
join public.organizations organization on organization.id=provisioning.client_organization_id
where organization.name='Fictional Expired Client';
set local request.jwt.claim.sub = '81000000-0000-4000-8000-000000000006';
set local request.jwt.claim.role = 'authenticated';
set local role authenticated;
select throws_ok(
  $$select * from public.get_initial_client_access_invitation_preview('aci1_' || repeat('d',64))$$,
  '42501', 'CLIENT_ACCESS_INVITATION_UNAVAILABLE', 'expired invitation fails closed'
);
reset role;

-- Revocation is terminal, replay-safe, and removes preview access.
set local request.jwt.claim.sub = '81000000-0000-4000-8000-000000000001';
set local request.jwt.claim.role = 'authenticated';
set local role authenticated;
insert into invitation_test_results
select 'revoked', issued.* from public.issue_initial_client_access_invitation(
  (select client_key from invitation_test_clients where scenario='revoked'),
  'owner', 'owner.revoked@invitation.test', 24,
  '86000000-0000-4000-8000-000000000003'
) issued;
select results_eq(
  $$select status::text, replayed from public.revoke_initial_client_access_invitation(
    (select invitation_key from invitation_test_results where scenario='revoked'), 1,
    '88000000-0000-4000-8000-000000000001'
  )$$,
  $$values ('revoked'::text, false)$$, 'issuer can revoke a pending invitation once'
);
select results_eq(
  $$select status::text, replayed from public.revoke_initial_client_access_invitation(
    (select invitation_key from invitation_test_results where scenario='revoked'), 1,
    '88000000-0000-4000-8000-000000000001'
  )$$,
  $$values ('revoked'::text, true)$$, 'exact revocation replay is safe'
);
reset role;
set local request.jwt.claim.sub = '81000000-0000-4000-8000-000000000007';
set local request.jwt.claim.role = 'authenticated';
set local role authenticated;
select throws_ok(
  $$select * from public.get_initial_client_access_invitation_preview(
    substring((select acceptance_path from invitation_test_results where scenario='revoked') from 14)
  )$$,
  '42501', 'CLIENT_ACCESS_INVITATION_UNAVAILABLE', 'revoked invitation fails closed'
);
reset role;

-- Inactive Organization and existing Membership conflict fail atomically.
set local request.jwt.claim.sub = '81000000-0000-4000-8000-000000000001';
set local request.jwt.claim.role = 'authenticated';
set local role authenticated;
insert into invitation_test_results
select 'inactive', issued.* from public.issue_initial_client_access_invitation(
  (select client_key from invitation_test_clients where scenario='inactive'),
  'owner', 'owner.inactive@invitation.test', 24,
  '86000000-0000-4000-8000-000000000004'
) issued;
insert into invitation_test_results
select 'conflict', issued.* from public.issue_initial_client_access_invitation(
  (select client_key from invitation_test_clients where scenario='conflict'),
  'owner', 'owner.conflict@invitation.test', 24,
  '86000000-0000-4000-8000-000000000005'
) issued;
reset role;
update public.organizations set status='archived'
where name='Fictional Inactive Client';
set local request.jwt.claim.sub = '81000000-0000-4000-8000-000000000008';
set local request.jwt.claim.role = 'authenticated';
set local role authenticated;
select throws_ok(
  $$select * from public.get_initial_client_access_invitation_preview(
    substring((select acceptance_path from invitation_test_results where scenario='inactive') from 14)
  )$$,
  '42501', 'CLIENT_ACCESS_INVITATION_UNAVAILABLE', 'inactive Organization fails closed'
);
reset role;

insert into public.organization_memberships(organization_id, user_id, role, status)
select id, '81000000-0000-4000-8000-000000000009', 'salesperson', 'active'
from public.organizations where name='Fictional Conflict Client';
set local request.jwt.claim.sub = '81000000-0000-4000-8000-000000000009';
set local request.jwt.claim.role = 'authenticated';
set local role authenticated;
create temporary table invitation_conflict_preview as
select * from public.get_initial_client_access_invitation_preview(
  substring((select acceptance_path from invitation_test_results where scenario='conflict') from 14)
);
grant select on invitation_conflict_preview to authenticated;
select throws_ok(
  $$select * from public.accept_initial_client_access_invitation(
    substring((select acceptance_path from invitation_test_results where scenario='conflict') from 14),
    (select invitation_key from invitation_conflict_preview), 1,
    '87000000-0000-4000-8000-000000000009'
  )$$,
  '23505', 'CLIENT_ACCESS_INVITATION_MEMBERSHIP_CONFLICT',
  'existing Membership conflicts rather than changing role'
);
reset role;
select is((select count(*)::integer from public.client_access_invitation_accept_operations
  where operation_id='87000000-0000-4000-8000-000000000009'), 0,
  'failed Membership conflict leaves no operation evidence');
select results_eq(
  $$select role::text from public.organization_memberships
    where user_id='81000000-0000-4000-8000-000000000009'$$,
  $$values ('salesperson'::text)$$,
  'failed acceptance never changes an existing Membership role'
);

select throws_ok(
  $$update public.client_access_invitation_events set action='accepted' where action='issued'$$,
  '55000', 'CLIENT_ACCESS_INVITATION_EVIDENCE_IMMUTABLE',
  'invitation events are immutable'
);
select throws_ok(
  $$delete from public.client_access_invitation_issue_operations$$,
  '55000', 'CLIENT_ACCESS_INVITATION_EVIDENCE_IMMUTABLE',
  'issuance replay evidence is immutable'
);
select ok((select pg_catalog.string_agg(result_snapshot::text, ' ')
  from public.client_access_invitation_accept_operations) !~ 'aci1_',
  'acceptance replay evidence contains no plaintext token');

select * from finish();
rollback;

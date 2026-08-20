begin;
create extension if not exists pgtap;
select no_plan();

select has_column('public', 'organizations', 'timezone_confirmed',
  'Organizations record explicit timezone confirmation evidence');
select col_type_is('public', 'organizations', 'timezone_confirmed',
  'boolean', 'Organization rows expose only coarse confirmation state');
select has_function('public', 'create_organization_with_owner_and_timezone',
  array['text', 'text'], 'explicit-timezone onboarding command exists');
select has_function('public', 'create_organization_with_owner',
  array['text'], 'legacy onboarding compatibility command remains available');
select has_function('public', 'get_selected_organization_configuration_status',
  array['uuid'], 'role-safe selected-Organization configuration status exists');
select has_function('public', 'get_selected_organization_timezone_configuration',
  array['uuid'], 'confirmation-aware timezone settings read exists');
select has_function('public', 'update_selected_organization_timezone',
  array['uuid', 'text', 'text', 'boolean', 'text'],
  'confirmation-aware timezone command exists');
select function_privs_are('public', 'create_organization_with_owner_and_timezone',
  array['text', 'text'], 'authenticated', array['EXECUTE'],
  'only authenticated callers can execute explicit onboarding');
select function_privs_are('public', 'get_selected_organization_configuration_status',
  array['uuid'], 'authenticated', array['EXECUTE'],
  'only authenticated callers can read configuration status');
select function_privs_are('public', 'get_selected_organization_timezone_configuration',
  array['uuid'], 'authenticated', array['EXECUTE'],
  'only authenticated callers can read rich timezone configuration');
select function_privs_are('public', 'update_selected_organization_timezone',
  array['uuid', 'text', 'text', 'boolean', 'text'],
  'authenticated', array['EXECUTE'],
  'only authenticated callers can execute confirmation-aware timezone updates');
select function_privs_are('public', 'update_selected_organization_timezone',
  array['uuid', 'text', 'text', 'text'], 'authenticated', array['EXECUTE'],
  'legacy timezone compatibility remains authenticated-only');
select ok(not pg_catalog.has_function_privilege(
  'anon', 'public.create_organization_with_owner_and_timezone(text,text)', 'EXECUTE'
), 'anonymous callers cannot execute explicit onboarding');
select ok(not pg_catalog.has_function_privilege(
  'service_role', 'public.create_organization_with_owner_and_timezone(text,text)', 'EXECUTE'
), 'service role cannot execute user onboarding');
select ok(not pg_catalog.has_function_privilege(
  'anon', 'public.get_selected_organization_configuration_status(uuid)', 'EXECUTE'
), 'anonymous callers cannot read configuration status');
select ok(not pg_catalog.has_function_privilege(
  'service_role', 'public.get_selected_organization_timezone_configuration(uuid)', 'EXECUTE'
), 'service role cannot bypass rich settings authority');
select ok(not pg_catalog.has_function_privilege(
  'anon', 'public.update_selected_organization_timezone(uuid,text,text,boolean,text)', 'EXECUTE'
), 'anonymous callers cannot execute confirmation-aware updates');
select ok(not pg_catalog.has_function_privilege(
  'service_role', 'public.update_selected_organization_timezone(uuid,text,text,boolean,text)', 'EXECUTE'
), 'service role cannot bypass confirmation-aware update authority');
select ok(not pg_catalog.has_function_privilege(
  'authenticated', 'public.clear_stale_organization_timezone_confirmation()', 'EXECUTE'
), 'trigger helper is not directly executable by authenticated callers');
select ok(not pg_catalog.has_function_privilege(
  'authenticated', 'public.get_command_center_attention_pre_onboarding(uuid,integer)', 'EXECUTE'
), 'renamed pre-onboarding attention implementation remains private');
select ok(not pg_catalog.has_function_privilege(
  'authenticated', 'public.get_command_center_service_attention_pre_onboarding(uuid,integer)', 'EXECUTE'
), 'renamed pre-onboarding Service attention implementation remains private');
select ok(not exists (
  select 1
  from pg_catalog.pg_proc as procedure
  cross join lateral pg_catalog.aclexplode(
    coalesce(
      procedure.proacl,
      pg_catalog.acldefault('f', procedure.proowner)
    )
  ) as privilege
  where procedure.pronamespace = 'public'::pg_catalog.regnamespace
    and procedure.proname in (
      'create_organization_with_owner_and_timezone',
      'get_selected_organization_configuration_status',
      'get_selected_organization_timezone_configuration',
      'update_selected_organization_timezone',
      'clear_stale_organization_timezone_confirmation',
      'get_command_center_attention_pre_onboarding',
      'get_command_center_service_attention_pre_onboarding'
    )
    and privilege.grantee = 0
    and privilege.privilege_type = 'EXECUTE'
), 'new and renamed onboarding functions grant no execution to PUBLIC');

insert into auth.users(
  id, email, encrypted_password, raw_user_meta_data, created_at, updated_at
) values
  ('b0100000-0000-4000-8000-000000000001', 'explicit-onboarding@example.com', 'x', '{}', now(), now()),
  ('b0100000-0000-4000-8000-000000000002', 'legacy-onboarding@example.com', 'x', '{}', now(), now()),
  ('b0100000-0000-4000-8000-000000000003', 'manager-onboarding@example.com', 'x', '{}', now(), now());

create temporary table onboarding_results(
  explicit_organization_id uuid,
  legacy_organization_id uuid,
  legacy_context_key text
);
grant select, insert, update on onboarding_results to authenticated;

set local role authenticated;
select set_config('request.jwt.claim.sub', 'b0100000-0000-4000-8000-000000000001', true);

select throws_ok($$select public.create_organization_with_owner_and_timezone(
  'Invalid timezone Organization', 'Not/A_Timezone'
)$$, '22023', 'INVALID_ORGANIZATION',
  'PostgreSQL timezone names remain authoritative during onboarding');
select is((select count(*) from public.organizations
  where name = 'Invalid timezone Organization'), 0::bigint,
  'invalid onboarding leaves no Organization residue');

insert into onboarding_results(explicit_organization_id)
select public.create_organization_with_owner_and_timezone(
  'Explicit Timezone Organization', 'America/Chicago'
);

select is((select organization.timezone
  from public.organizations as organization
  where organization.id = (select explicit_organization_id from onboarding_results)),
  'America/Chicago', 'explicit onboarding stores the selected IANA timezone');
select ok((select organization.timezone_confirmed
  from public.organizations as organization
  where organization.id = (select explicit_organization_id from onboarding_results)),
  'explicit onboarding records confirmation evidence atomically');
select is((select count(*) from public.organization_memberships as membership
  where membership.organization_id = (
    select explicit_organization_id from onboarding_results
  ) and membership.user_id = 'b0100000-0000-4000-8000-000000000001'
    and membership.role = 'owner' and membership.status = 'active'),
  1::bigint, 'explicit onboarding creates exactly one active Owner membership');
select is((select count(*) from public.profiles as profile
  where profile.id = 'b0100000-0000-4000-8000-000000000001'
    and profile.active_organization_id = (
      select explicit_organization_id from onboarding_results
    )), 1::bigint, 'explicit onboarding selects the new Organization atomically');
select is((select count(*) from public.audit_events as audit
  where audit.organization_id = (
    select explicit_organization_id from onboarding_results
  ) and audit.event_type = 'organization.created'
    and audit.details = '{"timezone_confirmed": true}'::jsonb),
  1::bigint, 'explicit onboarding records singular safe creation evidence');
select is((select count(*)
  from public.get_command_center_operational_attention(
    (select explicit_organization_id from onboarding_results), 100
  ) where condition_code = 'organization_timezone_unconfirmed'),
  0::bigint, 'explicit onboarding starts without a timezone confirmation blocker');
select throws_ok($$select public.create_organization_with_owner_and_timezone(
  'Repeat Explicit Organization', 'UTC'
)$$, '42501', 'ONBOARDING_ALREADY_COMPLETE',
  'explicit onboarding preserves repeat-onboarding denial');

select set_config('request.jwt.claim.sub', 'b0100000-0000-4000-8000-000000000002', true);
update onboarding_results
set legacy_organization_id = public.create_organization_with_owner(
  'Legacy Unconfirmed Organization'
);
update onboarding_results
set legacy_context_key = configuration.context_key
from public.get_selected_organization_timezone_configuration(
  (select legacy_organization_id from onboarding_results)
) as configuration;

select ok((select not organization.timezone_confirmed
  from public.organizations as organization
  where organization.id = (select legacy_organization_id from onboarding_results)),
  'legacy onboarding remains compatible without inventing confirmation evidence');
select is((select timezone_confirmed
  from public.get_selected_organization_configuration_status(
    (select legacy_organization_id from onboarding_results)
  )), false, 'legacy Organization exposes one coarse unconfirmed status');
select is((select timezone_confirmed
  from public.get_selected_organization_timezone_configuration(
    (select legacy_organization_id from onboarding_results)
  )), false, 'authorized settings read exposes confirmation state');
select is((select count(*)
  from public.get_command_center_operational_attention(
    (select legacy_organization_id from onboarding_results), 100
  ) where condition_code = 'organization_timezone_unconfirmed'
    and severity = 'critical' and can_act),
  1::bigint, 'legacy Owner receives one actionable critical confirmation blocker');
select is((select condition_code
  from public.get_command_center_operational_attention(
    (select legacy_organization_id from onboarding_results), 1
  )), 'organization_timezone_unconfirmed',
  'configuration confirmation remains visible at the smallest attention limit');
select ok((select evaluation_complete and not no_visible_attention
  from public.get_command_center_evaluation(
    (select legacy_organization_id from onboarding_results), 100
  )), 'unconfirmed timezone prevents a healthy Command Center evaluation');

reset role;
insert into public.organization_memberships(
  organization_id, user_id, role, status
) values (
  (select legacy_organization_id from onboarding_results),
  'b0100000-0000-4000-8000-000000000003', 'sales_manager', 'active'
);
insert into public.profiles(
  id, display_name, normalized_email, active_organization_id, status
) values (
  'b0100000-0000-4000-8000-000000000003', 'Onboarding Manager',
  'manager-onboarding@example.com',
  (select legacy_organization_id from onboarding_results), 'active'
);

set local role authenticated;
select set_config('request.jwt.claim.sub', 'b0100000-0000-4000-8000-000000000003', true);
select is((select count(*)
  from public.get_command_center_operational_attention(
    (select legacy_organization_id from onboarding_results), 100
  ) where condition_code = 'organization_timezone_unconfirmed'
    and not can_act
    and display_title = 'Organization setup requires administrator attention'),
  1::bigint, 'non-administrative roles receive one coarse non-actionable blocker');

select set_config('request.jwt.claim.sub', 'b0100000-0000-4000-8000-000000000002', true);

select is((select changed
  from public.update_selected_organization_timezone(
    (select legacy_organization_id from onboarding_results),
    (select legacy_context_key from onboarding_results),
    'America/New_York', false, 'America/New_York'
  )), true, 'saving the unchanged legacy timezone records confirmation');
select is((select replayed
  from public.update_selected_organization_timezone(
    (select legacy_organization_id from onboarding_results),
    (select legacy_context_key from onboarding_results),
    'America/New_York', false, 'America/New_York'
  )), true, 'exact confirmation retry is an idempotent replay');
select is((select count(*) from public.audit_events as audit
  where audit.organization_id = (
    select legacy_organization_id from onboarding_results
  ) and audit.event_type = 'organization.timezone_confirmed'),
  1::bigint, 'confirmation replay does not duplicate audit evidence');
select throws_ok($$select * from public.update_selected_organization_timezone(
  (select legacy_organization_id from onboarding_results),
  (select legacy_context_key from onboarding_results),
  'America/New_York', false, 'UTC'
)$$, '40001', 'ORGANIZATION_TIMEZONE_STALE',
  'confirmation-state drift rejects a stale tab changing the timezone');
select is((select changed
  from public.update_selected_organization_timezone(
    (select legacy_organization_id from onboarding_results),
    (select legacy_context_key from onboarding_results),
    'America/New_York', true, 'UTC'
  )), true, 'confirmed timezone remains deliberately changeable');
select is((select count(*) from public.audit_events as audit
  where audit.organization_id = (
    select legacy_organization_id from onboarding_results
  ) and audit.event_type = 'organization.timezone_updated'),
  1::bigint, 'timezone change records one immutable audit event');
select throws_ok($$select * from public.update_selected_organization_timezone(
  (select legacy_organization_id from onboarding_results),
  (select legacy_context_key from onboarding_results),
  'UTC', true, 'Not/A_Timezone'
)$$, '22023', 'ORGANIZATION_TIMEZONE_INVALID',
  'confirmation-aware settings retain PostgreSQL IANA validation');

reset role;
update public.organizations
set timezone = 'America/Denver', timezone_confirmed = true
where id = (select legacy_organization_id from onboarding_results);
select ok((select not organization.timezone_confirmed
  from public.organizations as organization
  where organization.id = (select legacy_organization_id from onboarding_results)),
  'a later timezone change cannot retain stale confirmation evidence');

set local role authenticated;
select set_config('request.jwt.claim.sub', 'b0100000-0000-4000-8000-000000000002', true);
select is((select changed
  from public.update_selected_organization_timezone(
    (select legacy_organization_id from onboarding_results),
    (select legacy_context_key from onboarding_results),
    'America/Denver', 'America/Denver'
  )), true, 'legacy settings command remains able to confirm the current timezone');
select is((select timezone_confirmed
  from public.get_selected_organization_configuration_status(
    (select legacy_organization_id from onboarding_results)
  )), true, 'legacy settings compatibility restores confirmation evidence');

reset role;
insert into public.organization_memberships(
  organization_id, user_id, role, status
) values (
  (select legacy_organization_id from onboarding_results),
  'b0100000-0000-4000-8000-000000000001', 'owner', 'active'
);

set local role authenticated;
select set_config('request.jwt.claim.sub', 'b0100000-0000-4000-8000-000000000003', true);
select is((select timezone_confirmed
  from public.get_selected_organization_configuration_status(
    (select legacy_organization_id from onboarding_results)
  )), true, 'non-administrative internal roles receive only safe readiness status');
select throws_ok($$select * from public.get_selected_organization_timezone_settings(
  (select legacy_organization_id from onboarding_results)
)$$, '42501', 'NOT_AUTHORIZED',
  'non-administrative roles cannot read timezone settings');
select throws_ok($$select * from public.update_selected_organization_timezone(
  (select legacy_organization_id from onboarding_results),
  (select legacy_context_key from onboarding_results),
  'UTC', true, 'America/Denver'
)$$, '42501', 'NOT_AUTHORIZED',
  'non-administrative roles cannot mutate timezone configuration');

reset role;
update public.organization_memberships
set role = 'sales_manager'
where organization_id = (select legacy_organization_id from onboarding_results)
  and user_id = 'b0100000-0000-4000-8000-000000000002';
set local role authenticated;
select set_config('request.jwt.claim.sub', 'b0100000-0000-4000-8000-000000000002', true);
select throws_ok($$select * from public.update_selected_organization_timezone(
  (select legacy_organization_id from onboarding_results),
  (select legacy_context_key from onboarding_results),
  'America/Denver', true, 'UTC'
)$$, '42501', 'NOT_AUTHORIZED',
  'settings command revalidates current Membership role before mutation');

select set_config('request.jwt.claim.sub', 'b0100000-0000-4000-8000-000000000001', true);
select throws_ok($$select * from public.get_selected_organization_configuration_status(
  (select legacy_organization_id from onboarding_results)
)$$, '42501', 'NOT_AUTHORIZED',
  'multi-membership actor cannot override the selected Organization');

select * from finish();
rollback;

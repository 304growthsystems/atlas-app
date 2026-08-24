begin;
create extension if not exists pgtap;
select no_plan();

select enum_has_labels('public', 'managed_lead_stage',
  array['new','follow_up','qualified','closed_won','closed_lost','converted'],
  'managed lead stages are constrained');
select enum_has_labels('public', 'managed_lead_contact_channel',
  array['email','phone','meeting','other'],
  'contact channels are constrained');
select enum_has_labels('public', 'managed_lead_contact_outcome',
  array['connected','left_message','no_answer','email_sent','meeting_held','other'],
  'contact outcomes are constrained');
select has_table('public', 'managed_leads', 'private lead aggregate exists');
select has_table('public', 'managed_lead_contact_attempts', 'attempt evidence exists');
select has_table('public', 'managed_lead_operations', 'replay evidence exists');
select has_trigger('public', 'managed_leads', 'managed_leads_guard_mutation',
  'lead changes require the command boundary');
select has_trigger('public', 'managed_lead_contact_attempts',
  'managed_lead_attempts_reject_mutation', 'attempt evidence is immutable');
select has_trigger('public', 'managed_lead_operations',
  'managed_lead_operations_reject_mutation', 'operation evidence is immutable');
select table_privs_are('public', private_table, application_role, array[]::text[],
  application_role || ' has no direct ' || private_table || ' privileges')
from (values ('managed_leads'), ('managed_lead_contact_attempts'),
  ('managed_lead_operations')) as private_tables(private_table)
cross join (values ('anon'), ('authenticated'), ('service_role'))
  as application_roles(application_role);
select policies_are('public', private_table, array[]::text[],
  private_table || ' has no permissive RLS policies')
from (values ('managed_leads'), ('managed_lead_contact_attempts'),
  ('managed_lead_operations')) as private_tables(private_table);
select function_privs_are('public', function_name, argument_types,
  'authenticated', array['EXECUTE'], function_name || ' is an RPC boundary')
from (values
  ('get_managed_lead_assignees', array['uuid']::text[]),
  ('get_managed_leads', array['uuid','integer']::text[]),
  ('create_managed_lead', array['uuid','text','text','text','text','text',
    'text','text','date','uuid']::text[]),
  ('record_managed_lead_contact_attempt', array['uuid','text',
    'managed_lead_contact_channel','managed_lead_contact_outcome','text',
    'managed_lead_stage','date','uuid','bigint']::text[])
) as functions(function_name, argument_types);
select ok(not pg_catalog.has_function_privilege('authenticated', private_function,
  'EXECUTE'), private_function || ' remains private')
from (values
  ('public.resolve_managed_lead_actor_context(uuid)'),
  ('public.managed_lead_key(uuid,uuid,uuid)'),
  ('public.managed_lead_assignee_key(uuid,uuid,uuid)'),
  ('public.managed_lead_command_fingerprint(jsonb)'),
  ('public.guard_managed_lead_mutation()')
) as private_functions(private_function);
select is_empty($$
  select column_name from information_schema.columns
  where table_schema = 'public' and table_name = 'managed_leads'
    and column_name in ('estimated_value_cents','price_cents','amount_cents',
      'campaign_id','advertiser_id','mailing_id')
$$, 'lead persistence has no financial, Campaign, Advertiser, or Direct Mail fields');
select throws_ok($$select public.canonical_managed_lead_text(
  U&'Atlas\200BDental',160,true)$$,
  '22023','MANAGED_LEAD_INVALID_INPUT',
  'Unicode format controls are rejected');
select is(public.canonical_managed_lead_text('  Angstrom ' || U&'\212B',160,true),
  'Angstrom ' || U&'\00C5', 'text is NFKC-normalized and trimmed');

insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
values
  ('f1100000-0000-4000-8000-000000000001','lead-admin@example.com','x','{}',now(),now()),
  ('f1100000-0000-4000-8000-000000000002','lead-sales@example.com','x','{}',now(),now()),
  ('f1100000-0000-4000-8000-000000000003','lead-finance@example.com','x','{}',now(),now()),
  ('f1100000-0000-4000-8000-000000000004','lead-client@example.com','x','{}',now(),now());

insert into public.organizations(id,name,timezone,timezone_confirmed,status) values
  ('f1200000-0000-4000-8000-000000000001','304 Lead Provider','America/New_York',true,'active'),
  ('f1200000-0000-4000-8000-000000000002','Managed Lead Client','America/New_York',true,'active');

insert into public.organization_memberships(id,organization_id,user_id,role,status) values
  ('f1300000-0000-4000-8000-000000000001','f1200000-0000-4000-8000-000000000001','f1100000-0000-4000-8000-000000000001','owner','active'),
  ('f1300000-0000-4000-8000-000000000002','f1200000-0000-4000-8000-000000000001','f1100000-0000-4000-8000-000000000002','salesperson','active'),
  ('f1300000-0000-4000-8000-000000000003','f1200000-0000-4000-8000-000000000001','f1100000-0000-4000-8000-000000000003','finance','active'),
  ('f1300000-0000-4000-8000-000000000004','f1200000-0000-4000-8000-000000000002','f1100000-0000-4000-8000-000000000004','owner','active'),
  ('f1310000-0000-4000-8000-000000000001','f1200000-0000-4000-8000-000000000002','f1100000-0000-4000-8000-000000000001','administrator','archived'),
  ('f1310000-0000-4000-8000-000000000002','f1200000-0000-4000-8000-000000000002','f1100000-0000-4000-8000-000000000002','salesperson','archived'),
  ('f1310000-0000-4000-8000-000000000003','f1200000-0000-4000-8000-000000000002','f1100000-0000-4000-8000-000000000003','finance','archived');

insert into public.profiles(id,display_name,normalized_email,active_organization_id,status)
values
  ('f1100000-0000-4000-8000-000000000001','Lead Administrator','lead-admin@example.com','f1200000-0000-4000-8000-000000000002','active'),
  ('f1100000-0000-4000-8000-000000000002','Lead Salesperson','lead-sales@example.com','f1200000-0000-4000-8000-000000000002','active'),
  ('f1100000-0000-4000-8000-000000000003','Lead Finance','lead-finance@example.com','f1200000-0000-4000-8000-000000000002','active'),
  ('f1100000-0000-4000-8000-000000000004','Client Owner','lead-client@example.com','f1200000-0000-4000-8000-000000000002','active');

insert into public.managed_service_relationships(
  id,provider_organization_id,client_organization_id,scopes,status
) values ('f1400000-0000-4000-8000-000000000001',
  'f1200000-0000-4000-8000-000000000001',
  'f1200000-0000-4000-8000-000000000002',
  array['sales']::public.managed_service_scope[],'active');
insert into public.managed_service_operator_assignments(
  id,relationship_id,provider_organization_id,client_organization_id,
  operator_user_id,provider_membership_id,execution_membership_id,
  effective_role,scopes,status
) values
  ('f1500000-0000-4000-8000-000000000001','f1400000-0000-4000-8000-000000000001',
    'f1200000-0000-4000-8000-000000000001','f1200000-0000-4000-8000-000000000002',
    'f1100000-0000-4000-8000-000000000001','f1300000-0000-4000-8000-000000000001',
    'f1310000-0000-4000-8000-000000000001','administrator',
    array['sales']::public.managed_service_scope[],'active'),
  ('f1500000-0000-4000-8000-000000000002','f1400000-0000-4000-8000-000000000001',
    'f1200000-0000-4000-8000-000000000001','f1200000-0000-4000-8000-000000000002',
    'f1100000-0000-4000-8000-000000000002','f1300000-0000-4000-8000-000000000002',
    'f1310000-0000-4000-8000-000000000002','salesperson',
    array['sales']::public.managed_service_scope[],'active'),
  ('f1500000-0000-4000-8000-000000000003','f1400000-0000-4000-8000-000000000001',
    'f1200000-0000-4000-8000-000000000001','f1200000-0000-4000-8000-000000000002',
    'f1100000-0000-4000-8000-000000000003','f1300000-0000-4000-8000-000000000003',
    'f1310000-0000-4000-8000-000000000003','finance',
    array['sales']::public.managed_service_scope[],'active');

update public.profiles set active_managed_service_assignment_id = case id
  when 'f1100000-0000-4000-8000-000000000001' then 'f1500000-0000-4000-8000-000000000001'::uuid
  when 'f1100000-0000-4000-8000-000000000002' then 'f1500000-0000-4000-8000-000000000002'::uuid
  when 'f1100000-0000-4000-8000-000000000003' then 'f1500000-0000-4000-8000-000000000003'::uuid
end where id in (
  'f1100000-0000-4000-8000-000000000001',
  'f1100000-0000-4000-8000-000000000002',
  'f1100000-0000-4000-8000-000000000003'
);

select pg_catalog.set_config('atlas.test_lead_assignee_key',
  public.managed_lead_assignee_key(
    'f1100000-0000-4000-8000-000000000001',
    'f1500000-0000-4000-8000-000000000002',
    'f1400000-0000-4000-8000-000000000001'
  ), true);

set local request.jwt.claim.sub = 'f1100000-0000-4000-8000-000000000001';
set local request.jwt.claim.role = 'authenticated';
set local role authenticated;
select is((select pg_catalog.count(*)::bigint from public.get_managed_lead_assignees(
  'f1200000-0000-4000-8000-000000000002')), 2::bigint,
  'administrator sees only authorized Sales assignees');
select pg_catalog.set_config('atlas.test_lead_key', (select lead_key
  from public.create_managed_lead(
    'f1200000-0000-4000-8000-000000000002',
    pg_catalog.current_setting('atlas.test_lead_assignee_key'),
    '  Atlas Dental  ', ' Morgan Lee ', 'MORGAN@EXAMPLE.COM', null,
    ' Referral ', 'Requested website support.',
    pg_catalog.timezone('America/New_York', pg_catalog.statement_timestamp())::date - 1,
    'f1600000-0000-4000-8000-000000000001'
  )), true);
select is((select lead_stage::text from public.create_managed_lead(
    'f1200000-0000-4000-8000-000000000002',
    pg_catalog.current_setting('atlas.test_lead_assignee_key'),
    'Atlas Dental', 'Morgan Lee', 'morgan@example.com', null,
    'Referral', 'Requested website support.',
    pg_catalog.timezone('America/New_York', pg_catalog.statement_timestamp())::date - 1,
    'f1600000-0000-4000-8000-000000000001'
  ) where replayed), 'new', 'exact create replay returns the original snapshot');
select throws_ok(pg_catalog.format($sql$select * from public.create_managed_lead(
    'f1200000-0000-4000-8000-000000000002', %L,
    'Changed Business', 'Morgan Lee', 'morgan@example.com', null,
    'Referral', null, current_date,
    'f1600000-0000-4000-8000-000000000001')$sql$,
    pg_catalog.current_setting('atlas.test_lead_assignee_key')),
  '23505','MANAGED_LEAD_OPERATION_CONFLICT',
  'changed create replay conflicts');
reset role;

select is((select business_name from public.managed_leads), 'Atlas Dental',
  'normalized business name is authoritative');
select is((select contact_email from public.managed_leads), 'morgan@example.com',
  'email is normalized');
select is((select assigned_assignment_id from public.managed_leads),
  'f1500000-0000-4000-8000-000000000002'::uuid,
  'assignee is explicit and assignment-bound');
select is((select pg_catalog.count(*) from public.opportunities), 0::bigint,
  'generic lead intake creates no Direct Mail Opportunity');
select pg_catalog.set_config('atlas.test_sales_lead_key',
  public.managed_lead_key(
    'f1100000-0000-4000-8000-000000000002',
    (select id from public.managed_leads),
    'f1200000-0000-4000-8000-000000000002'
  ), true);

set local request.jwt.claim.sub = 'f1100000-0000-4000-8000-000000000002';
set local role authenticated;
select is((select urgency_code from public.get_managed_leads(
  'f1200000-0000-4000-8000-000000000002',100)), 'overdue',
  'Client-local follow-up date produces overdue attention');
select pg_catalog.set_config('atlas.test_attempt_stage', (select lead_stage::text
  from public.record_managed_lead_contact_attempt(
    'f1200000-0000-4000-8000-000000000002',
    pg_catalog.current_setting('atlas.test_sales_lead_key'),
    'phone','left_message','Left a voicemail with the next step.',
    'follow_up',current_date + 2,
    'f1600000-0000-4000-8000-000000000002',1
  )), true);
select is(pg_catalog.current_setting('atlas.test_attempt_stage'), 'follow_up',
  'assignee records contact evidence and next follow-up');
select is((select replayed from public.record_managed_lead_contact_attempt(
    'f1200000-0000-4000-8000-000000000002',
    pg_catalog.current_setting('atlas.test_sales_lead_key'),
    'phone','left_message','Left a voicemail with the next step.',
    'follow_up',current_date + 2,
    'f1600000-0000-4000-8000-000000000002',1
  )), true, 'exact attempt replay is preserved');
select throws_ok(pg_catalog.format($sql$select * from public.record_managed_lead_contact_attempt(
    'f1200000-0000-4000-8000-000000000002', %L,
    'phone','connected','Changed evidence','qualified',current_date + 3,
    'f1600000-0000-4000-8000-000000000002',1)$sql$,
    pg_catalog.current_setting('atlas.test_sales_lead_key')),
  '23505','MANAGED_LEAD_OPERATION_CONFLICT',
  'changed attempt replay conflicts');
select throws_ok(pg_catalog.format($sql$select * from public.record_managed_lead_contact_attempt(
    'f1200000-0000-4000-8000-000000000002', %L,
    'email','email_sent','Sent follow-up.','follow_up',current_date + 4,
    'f1600000-0000-4000-8000-000000000003',1)$sql$,
    pg_catalog.current_setting('atlas.test_sales_lead_key')),
  '40001','MANAGED_LEAD_STALE_VERSION',
  'stale lead version is rejected');
reset role;

select is((select pg_catalog.count(*) from public.managed_lead_contact_attempts),
  1::bigint, 'one immutable attempt row exists after replay and conflicts');
select is((select version from public.managed_leads), 2::bigint,
  'one successful attempt advances the lead once');
select is((select pg_catalog.count(*) from public.managed_lead_operations),
  2::bigint, 'only successful create and attempt operations persist');
select throws_ok($$delete from public.managed_lead_contact_attempts$$,
  '55000','MANAGED_LEAD_INVARIANT_FAILURE',
  'attempt evidence cannot be deleted');

set local request.jwt.claim.sub = 'f1100000-0000-4000-8000-000000000003';
set local role authenticated;
select throws_ok($$select * from public.get_managed_leads(
  'f1200000-0000-4000-8000-000000000002',100)$$,
  '42501','NOT_AUTHORIZED',
  'Finance effective role cannot use Managed Sales');
reset role;

set local request.jwt.claim.sub = 'f1100000-0000-4000-8000-000000000004';
set local role authenticated;
select throws_ok($$select * from public.get_managed_leads(
  'f1200000-0000-4000-8000-000000000002',100)$$,
  '42501','NOT_AUTHORIZED',
  'direct Client membership does not inherit provider Sales authority');
reset role;

update public.organizations set timezone_confirmed = false
where id = 'f1200000-0000-4000-8000-000000000002';
set local request.jwt.claim.sub = 'f1100000-0000-4000-8000-000000000002';
set local role authenticated;
select is((select evaluation_complete from public.get_managed_leads(
  'f1200000-0000-4000-8000-000000000002',100)), false,
  'unconfirmed Client timezone prevents complete attention semantics');
reset role;

update public.managed_service_operator_assignments set status = 'revoked',
  revoked_at = pg_catalog.transaction_timestamp(), version = version + 1
where id = 'f1500000-0000-4000-8000-000000000002';
set local request.jwt.claim.sub = 'f1100000-0000-4000-8000-000000000002';
set local role authenticated;
select throws_ok($$select * from public.get_managed_leads(
  'f1200000-0000-4000-8000-000000000002',100)$$,
  '42501','NOT_AUTHORIZED',
  'assignment revocation immediately removes lead access');
reset role;

select * from finish();
rollback;

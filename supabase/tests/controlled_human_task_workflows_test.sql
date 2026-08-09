begin;
create extension if not exists pgtap;
select no_plan();

-- Exact browser command surface and SECURITY DEFINER posture.
select has_function('public', command.name, command.arguments,
  command.name || ' exact signature exists')
from (values
  ('create_task', array['uuid','uuid','text','text','text','uuid','timestamp with time zone','text','uuid']::text[]),
  ('create_task_from_attention', array['uuid','uuid','text','text','text','text','uuid','timestamp with time zone']::text[]),
  ('start_task', array['uuid','uuid','uuid']::text[]),
  ('return_task_to_open', array['uuid','uuid','uuid']::text[]),
  ('complete_task', array['uuid','uuid','uuid']::text[]),
  ('cancel_task', array['uuid','uuid','uuid']::text[]),
  ('assign_task', array['uuid','uuid','uuid','uuid']::text[]),
  ('update_task_due_at', array['uuid','uuid','uuid','timestamp with time zone']::text[]),
  ('update_task_priority', array['uuid','uuid','uuid','text']::text[]),
  ('update_task_details', array['uuid','uuid','uuid','boolean','text','boolean','text']::text[]),
  ('update_task_relation', array['uuid','uuid','uuid','text','uuid']::text[])
) as command(name, arguments);

select is_definer('public', command.name, command.arguments,
  command.name || ' is SECURITY DEFINER')
from (values
  ('create_task', array['uuid','uuid','text','text','text','uuid','timestamp with time zone','text','uuid']::text[]),
  ('create_task_from_attention', array['uuid','uuid','text','text','text','text','uuid','timestamp with time zone']::text[]),
  ('start_task', array['uuid','uuid','uuid']::text[]),
  ('return_task_to_open', array['uuid','uuid','uuid']::text[]),
  ('complete_task', array['uuid','uuid','uuid']::text[]),
  ('cancel_task', array['uuid','uuid','uuid']::text[]),
  ('assign_task', array['uuid','uuid','uuid','uuid']::text[]),
  ('update_task_due_at', array['uuid','uuid','uuid','timestamp with time zone']::text[]),
  ('update_task_priority', array['uuid','uuid','uuid','text']::text[]),
  ('update_task_details', array['uuid','uuid','uuid','boolean','text','boolean','text']::text[]),
  ('update_task_relation', array['uuid','uuid','uuid','text','uuid']::text[])
) as command(name, arguments);

select is(
  procedure.proconfig,
  array['search_path=""']::text[],
  procedure.proname || ' has empty search_path'
)
from pg_catalog.pg_proc as procedure
join pg_catalog.pg_namespace as namespace on namespace.oid = procedure.pronamespace
where namespace.nspname = 'public'
  and procedure.proname in (
    'create_task','create_task_from_attention','start_task',
    'return_task_to_open','complete_task','cancel_task','assign_task',
    'update_task_due_at','update_task_priority','update_task_details',
    'update_task_relation'
  );

select is(
  pg_catalog.pg_get_userbyid(procedure.proowner),
  'postgres',
  procedure.proname || ' is postgres-owned'
)
from pg_catalog.pg_proc as procedure
join pg_catalog.pg_namespace as namespace on namespace.oid = procedure.pronamespace
where namespace.nspname = 'public'
  and procedure.proname in (
    'create_task','create_task_from_attention','start_task',
    'return_task_to_open','complete_task','cancel_task','assign_task',
    'update_task_due_at','update_task_priority','update_task_details',
    'update_task_relation'
  );

select function_privs_are('public', command.name, command.arguments,
  'authenticated', array['EXECUTE'], command.name || ' authenticated grant is exact')
from (values
  ('create_task', array['uuid','uuid','text','text','text','uuid','timestamp with time zone','text','uuid']::text[]),
  ('create_task_from_attention', array['uuid','uuid','text','text','text','text','uuid','timestamp with time zone']::text[]),
  ('start_task', array['uuid','uuid','uuid']::text[]),
  ('return_task_to_open', array['uuid','uuid','uuid']::text[]),
  ('complete_task', array['uuid','uuid','uuid']::text[]),
  ('cancel_task', array['uuid','uuid','uuid']::text[]),
  ('assign_task', array['uuid','uuid','uuid','uuid']::text[]),
  ('update_task_due_at', array['uuid','uuid','uuid','timestamp with time zone']::text[]),
  ('update_task_priority', array['uuid','uuid','uuid','text']::text[]),
  ('update_task_details', array['uuid','uuid','uuid','boolean','text','boolean','text']::text[]),
  ('update_task_relation', array['uuid','uuid','uuid','text','uuid']::text[])
) as command(name, arguments);

select function_privs_are('public', command.name, command.arguments,
  'anon', array[]::text[], command.name || ' denies anon')
from (values
  ('create_task', array['uuid','uuid','text','text','text','uuid','timestamp with time zone','text','uuid']::text[]),
  ('create_task_from_attention', array['uuid','uuid','text','text','text','text','uuid','timestamp with time zone']::text[]),
  ('start_task', array['uuid','uuid','uuid']::text[]),
  ('return_task_to_open', array['uuid','uuid','uuid']::text[]),
  ('complete_task', array['uuid','uuid','uuid']::text[]),
  ('cancel_task', array['uuid','uuid','uuid']::text[]),
  ('assign_task', array['uuid','uuid','uuid','uuid']::text[]),
  ('update_task_due_at', array['uuid','uuid','uuid','timestamp with time zone']::text[]),
  ('update_task_priority', array['uuid','uuid','uuid','text']::text[]),
  ('update_task_details', array['uuid','uuid','uuid','boolean','text','boolean','text']::text[]),
  ('update_task_relation', array['uuid','uuid','uuid','text','uuid']::text[])
) as command(name, arguments);

select function_privs_are('public', command.name, command.arguments,
  'service_role', array[]::text[], command.name || ' denies service role')
from (values
  ('create_task', array['uuid','uuid','text','text','text','uuid','timestamp with time zone','text','uuid']::text[]),
  ('create_task_from_attention', array['uuid','uuid','text','text','text','text','uuid','timestamp with time zone']::text[]),
  ('start_task', array['uuid','uuid','uuid']::text[]),
  ('return_task_to_open', array['uuid','uuid','uuid']::text[]),
  ('complete_task', array['uuid','uuid','uuid']::text[]),
  ('cancel_task', array['uuid','uuid','uuid']::text[]),
  ('assign_task', array['uuid','uuid','uuid','uuid']::text[]),
  ('update_task_due_at', array['uuid','uuid','uuid','timestamp with time zone']::text[]),
  ('update_task_priority', array['uuid','uuid','uuid','text']::text[]),
  ('update_task_details', array['uuid','uuid','uuid','boolean','text','boolean','text']::text[]),
  ('update_task_relation', array['uuid','uuid','uuid','text','uuid']::text[])
) as command(name, arguments);

select has_table('public','task_operations','immutable Task operation evidence exists');
select columns_are('public','task_operations',array[
  'organization_id','operation_id','task_id','operation_type',
  'request_fingerprint_sha256_checksum','task_event_id','result_snapshot',
  'created_at'
], 'Task operation columns are minimal and exact');
select ok((select relrowsecurity from pg_catalog.pg_class
  where oid='public.task_operations'::regclass),'Task operation RLS is enabled');
select policies_are('public','task_operations',array[]::text[],
  'Task operation evidence has zero policies');
select table_privs_are('public','task_operations','authenticated',array[]::text[],
  'browser has zero Task operation table privileges');
select table_privs_are('public','task_operations','service_role',array[]::text[],
  'service role has zero Task operation table privileges');
select is(
  (select pg_catalog.pg_get_indexdef('public.tasks_one_active_attention_condition_per_org_idx'::regclass)),
  'CREATE UNIQUE INDEX tasks_one_active_attention_condition_per_org_idx ON public.tasks USING btree (organization_id, source_attention_key) WHERE ((origin = ''from_attention''::text) AND (status = ANY (ARRAY[''open''::text, ''in_progress''::text])))',
  'active attention duplicate protection is exact'
);

-- Tenant, role, Membership, and domain fixtures.
insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
select
  ('f3b00000-0000-0000-0000-' || pg_catalog.lpad(n::text,12,'0'))::uuid,
  'f3b-' || n || '@example.com','x','{}'::jsonb,now(),now()
from pg_catalog.generate_series(1,10) as n;

insert into public.organizations(id,name,timezone,status) values
  ('f3b10000-0000-0000-0000-000000000001','F3B Primary','Invalid/Timezone','active'),
  ('f3b10000-0000-0000-0000-000000000002','F3B Foreign','America/New_York','active'),
  ('f3b10000-0000-0000-0000-000000000003','F3B Inactive','America/New_York','archived'),
  ('f3b10000-0000-0000-0000-000000000004','F3B Vanishing Attention','Invalid/Timezone','active');

insert into public.organization_memberships(id,organization_id,user_id,role,status) values
  ('f3b20000-0000-0000-0000-000000000001','f3b10000-0000-0000-0000-000000000001','f3b00000-0000-0000-0000-000000000001','owner','active'),
  ('f3b20000-0000-0000-0000-000000000002','f3b10000-0000-0000-0000-000000000001','f3b00000-0000-0000-0000-000000000002','administrator','active'),
  ('f3b20000-0000-0000-0000-000000000003','f3b10000-0000-0000-0000-000000000001','f3b00000-0000-0000-0000-000000000003','sales_manager','active'),
  ('f3b20000-0000-0000-0000-000000000004','f3b10000-0000-0000-0000-000000000001','f3b00000-0000-0000-0000-000000000004','finance','active'),
  ('f3b20000-0000-0000-0000-000000000005','f3b10000-0000-0000-0000-000000000001','f3b00000-0000-0000-0000-000000000005','designer','active'),
  ('f3b20000-0000-0000-0000-000000000006','f3b10000-0000-0000-0000-000000000001','f3b00000-0000-0000-0000-000000000006','salesperson','active'),
  ('f3b20000-0000-0000-0000-000000000007','f3b10000-0000-0000-0000-000000000001','f3b00000-0000-0000-0000-000000000007','salesperson','active'),
  ('f3b20000-0000-0000-0000-000000000008','f3b10000-0000-0000-0000-000000000001','f3b00000-0000-0000-0000-000000000008','advertiser','active'),
  ('f3b20000-0000-0000-0000-000000000009','f3b10000-0000-0000-0000-000000000001','f3b00000-0000-0000-0000-000000000009','designer','archived'),
  ('f3b20000-0000-0000-0000-000000000010','f3b10000-0000-0000-0000-000000000002','f3b00000-0000-0000-0000-000000000010','owner','active'),
  ('f3b20000-0000-0000-0000-000000000011','f3b10000-0000-0000-0000-000000000004','f3b00000-0000-0000-0000-000000000001','owner','active');

insert into public.profiles(id,normalized_email,active_organization_id,status)
select user_row.id,user_row.email,
  case user_row.id
    when 'f3b00000-0000-0000-0000-000000000010' then 'f3b10000-0000-0000-0000-000000000002'::uuid
    else 'f3b10000-0000-0000-0000-000000000001'::uuid end,
  'active'
from auth.users as user_row
where user_row.id::text like 'f3b%';

insert into public.campaigns(
  id,organization_id,name,territory,product_type,currency,
  publication_date,sales_deadline,artwork_deadline,proof_deadline,print_deadline,
  mailing_quantity,estimated_printing_cost_cents,estimated_postage_cost_cents,
  configured_slot_count,standard_slot_price_cents,status
) values
  ('f3b30000-0000-0000-0000-000000000001','f3b10000-0000-0000-0000-000000000001','Primary Campaign','East','Postcard','USD','2030-06-30','2030-01-01','2030-02-01','2030-03-01','2030-04-01',1000,100,100,1,1000,'selling'),
  ('f3b30000-0000-0000-0000-000000000002','f3b10000-0000-0000-0000-000000000002','Foreign Campaign','West','Postcard','USD','2030-06-30','2030-01-01','2030-02-01','2030-03-01','2030-04-01',1000,100,100,1,1000,'selling'),
  ('f3b30000-0000-0000-0000-000000000003','f3b10000-0000-0000-0000-000000000001','Production Campaign','East','Postcard','USD','2030-06-30','2030-01-01','2030-02-01','2030-03-01','2030-04-01',1000,100,100,1,1000,'proofing');
insert into public.campaign_slots(id,organization_id,campaign_id,identifier,side_or_section,status,standard_price_cents,currency) values
  ('f3b31000-0000-0000-0000-000000000001','f3b10000-0000-0000-0000-000000000001','f3b30000-0000-0000-0000-000000000001','A','Front','reserved',1000,'USD'),
  ('f3b31000-0000-0000-0000-000000000002','f3b10000-0000-0000-0000-000000000001','f3b30000-0000-0000-0000-000000000001','B','Back','reserved',1000,'USD');
insert into public.advertisers(id,organization_id,name,normalized_name,category) values
  ('f3b32000-0000-0000-0000-000000000001','f3b10000-0000-0000-0000-000000000001','Advertiser One','advertiser one','Retail'),
  ('f3b32000-0000-0000-0000-000000000002','f3b10000-0000-0000-0000-000000000001','Advertiser Two','advertiser two','Dining');
insert into public.opportunities(id,organization_id,advertiser_id,campaign_id,assigned_membership_id,stage) values
  ('f3b33000-0000-0000-0000-000000000001','f3b10000-0000-0000-0000-000000000001','f3b32000-0000-0000-0000-000000000001','f3b30000-0000-0000-0000-000000000001','f3b20000-0000-0000-0000-000000000006','reserved'),
  ('f3b33000-0000-0000-0000-000000000002','f3b10000-0000-0000-0000-000000000001','f3b32000-0000-0000-0000-000000000002','f3b30000-0000-0000-0000-000000000001','f3b20000-0000-0000-0000-000000000007','reserved');
insert into public.placements(id,organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency) values
  ('f3b34000-0000-0000-0000-000000000001','f3b10000-0000-0000-0000-000000000001','f3b30000-0000-0000-0000-000000000001','f3b31000-0000-0000-0000-000000000001','f3b32000-0000-0000-0000-000000000001','f3b33000-0000-0000-0000-000000000001','f3b20000-0000-0000-0000-000000000006','reserved',1000,'USD'),
  ('f3b34000-0000-0000-0000-000000000002','f3b10000-0000-0000-0000-000000000001','f3b30000-0000-0000-0000-000000000001','f3b31000-0000-0000-0000-000000000002','f3b32000-0000-0000-0000-000000000002','f3b33000-0000-0000-0000-000000000002','f3b20000-0000-0000-0000-000000000007','reserved',1000,'USD');
insert into public.payment_receipts(id,organization_id,advertiser_id,gross_amount_cents,currency,received_at,payment_method,recorded_by_membership_id,operation_id) values
  ('f3b35000-0000-0000-0000-000000000001','f3b10000-0000-0000-0000-000000000001','f3b32000-0000-0000-0000-000000000001',1000,'USD','2029-01-01','ach','f3b20000-0000-0000-0000-000000000004','f3b35100-0000-0000-0000-000000000001');
insert into public.campaign_production_releases(id,organization_id,campaign_id,operation_id,source_status,target_status,releasing_membership_id) values
  ('f3b36000-0000-0000-0000-000000000001','f3b10000-0000-0000-0000-000000000001','f3b30000-0000-0000-0000-000000000003','f3b36100-0000-0000-0000-000000000001','proofing','ready_for_print','f3b20000-0000-0000-0000-000000000005');
insert into public.campaign_production_packages(id,organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id) values
  ('f3b37000-0000-0000-0000-000000000001','f3b10000-0000-0000-0000-000000000001','f3b30000-0000-0000-0000-000000000003','f3b36000-0000-0000-0000-000000000001','f3b37100-0000-0000-0000-000000000001',1,'atlas.production-manifest.v1','{}',repeat('a',64),repeat('b',64),1,1,'f3b20000-0000-0000-0000-000000000005');

-- Authentication and selected-active-workspace enforcement.
set local role authenticated;
select throws_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b40000-0000-0000-0000-000000000001','No auth')$$,
  '28000','AUTH_REQUIRED','authentication is required');
reset role;
select set_config('request.jwt.claim.sub','f3b00000-0000-0000-0000-000000000008',true);
select throws_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b40000-0000-0000-0000-000000000002','Advertiser denied')$$,
  '42501','NOT_AUTHORIZED','Advertiser is denied');
select set_config('request.jwt.claim.sub','f3b00000-0000-0000-0000-000000000001',true);
select throws_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000004','f3b40000-0000-0000-0000-000000000003','Wrong selected org')$$,
  '42501','NOT_AUTHORIZED','non-selected Organization is denied');
update public.profiles set status='archived' where id='f3b00000-0000-0000-0000-000000000002';
select set_config('request.jwt.claim.sub','f3b00000-0000-0000-0000-000000000002',true);
select throws_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b40000-0000-0000-0000-000000000004','Inactive profile')$$,
  '42501','NOT_AUTHORIZED','inactive Profile is denied');
update public.profiles set status='active' where id='f3b00000-0000-0000-0000-000000000002';

-- Manual creation, canonicalization, replay, and conflict semantics.
select set_config('request.jwt.claim.sub','f3b00000-0000-0000-0000-000000000001',true);
create temporary table f3b_created as
select * from public.create_task(
  'f3b10000-0000-0000-0000-000000000001',
  'f3b41000-0000-0000-0000-000000000001',
  '  Ｍanual task  ','   ','high',
  'f3b20000-0000-0000-0000-000000000006','2030-05-01 12:00:00-04',
  'placement','f3b34000-0000-0000-0000-000000000001'
);
select is((select status from f3b_created),'open','manual Task starts open');
select is((select priority from f3b_created),'high','manual priority is authoritative');
select is((select due_at from f3b_created),'2030-05-01 16:00:00+00'::timestamptz,
  'timestamptz input preserves the exact instant');
select is((select title from public.tasks where id=(select task_id from f3b_created)),
  'Manual task','title is NFKC-normalized and trimmed');
select is((select description from public.tasks where id=(select task_id from f3b_created)),
  null::text,'blank optional description canonicalizes to NULL');
select is((select origin from public.tasks where id=(select task_id from f3b_created)),
  'manual','manual workflow fixes origin');
select is((select source_attention_key from public.tasks where id=(select task_id from f3b_created)),
  null::text,'manual workflow fixes attention lineage to NULL');
select is((select count(*) from public.task_events where task_id=(select task_id from f3b_created)),
  1::bigint,'first create appends exactly one event');
select is((select count(*) from public.task_operations where task_id=(select task_id from f3b_created)),
  1::bigint,'first create appends exactly one operation evidence row');
select is((select event_type from public.task_events where task_id=(select task_id from f3b_created)),
  'created','creation event type is exact');
select is((select actor_membership_id from public.task_events where task_id=(select task_id from f3b_created)),
  'f3b20000-0000-0000-0000-000000000001'::uuid,'event actor is trusted context');

select results_eq($$
  select task_id,replayed,updated_at from public.create_task(
    'f3b10000-0000-0000-0000-000000000001','f3b41000-0000-0000-0000-000000000001',
    'Manual task','', 'high','f3b20000-0000-0000-0000-000000000006',
    '2030-05-01 16:00:00+00','placement','f3b34000-0000-0000-0000-000000000001')
$$,$$
  select task_id,true,updated_at from f3b_created
$$,'same operation and canonical request returns exact historical replay');
select is((select count(*) from public.task_events where task_id=(select task_id from f3b_created)),
  1::bigint,'replay appends no event');
select throws_ok($$
  select * from public.create_task(
    'f3b10000-0000-0000-0000-000000000001','f3b41000-0000-0000-0000-000000000001',
    'Changed request')
$$,'55000','TASK_OPERATION_CONFLICT','changed request under operation conflicts');
select throws_ok(format($q$
  select * from public.start_task(
    'f3b10000-0000-0000-0000-000000000001',%L,
    'f3b41000-0000-0000-0000-000000000001')
$q$,(select task_id from f3b_created)),
  '55000','TASK_OPERATION_CONFLICT','same operation used for another command conflicts');

select throws_ok($$
  select * from public.create_task(
    'f3b10000-0000-0000-0000-000000000001','f3b41000-0000-0000-0000-000000000002',
    'Bad relation',null,'normal',null,null,'campaign','f3b30000-0000-0000-0000-000000000099')
$$,'22023','TASK_RELATION_INVALID','failed create rejects nonexistent relation');
select is((select count(*) from public.task_operations where operation_id='f3b41000-0000-0000-0000-000000000002'),
  0::bigint,'failed operation does not consume operation ID');
select lives_ok($$
  select * from public.create_task(
    'f3b10000-0000-0000-0000-000000000001','f3b41000-0000-0000-0000-000000000002',
    'Retry after failure',null,'normal',null,null,'campaign','f3b30000-0000-0000-0000-000000000001')
$$,'failed operation ID can be retried successfully');
select throws_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b41000-0000-0000-0000-000000000003',E'Bad\nTitle')$$,
  '22023','TASK_INVALID_INPUT','control character title is rejected');
select throws_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b41000-0000-0000-0000-000000000004','<bad>')$$,
  '22023','TASK_INVALID_INPUT','HTML delimiter title is rejected');
select throws_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b41000-0000-0000-0000-000000000005',repeat('x',201))$$,
  '22023','TASK_INVALID_INPUT','oversized title is rejected');
select throws_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b41000-0000-0000-0000-000000000006','Valid',repeat('x',4001))$$,
  '22023','TASK_INVALID_INPUT','oversized description is rejected');
select throws_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b41000-0000-0000-0000-000000000007','Valid',null,'low')$$,
  '22023','TASK_INVALID_INPUT','unknown priority is rejected');
select throws_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001',null,'Valid')$$,
  '22023','TASK_INVALID_INPUT','NULL operation ID is rejected');

-- Manual authority and sensitive relation matrix.
select set_config('request.jwt.claim.sub','f3b00000-0000-0000-0000-000000000003',true);
select lives_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b42000-0000-0000-0000-000000000001','Sales work',null,'normal','f3b20000-0000-0000-0000-000000000006',null,'campaign','f3b30000-0000-0000-0000-000000000001')$$,
  'Sales Manager creates scoped sales Task');
select throws_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b42000-0000-0000-0000-000000000002','Hidden receipt',null,'normal',null,null,'payment_receipt','f3b35000-0000-0000-0000-000000000001')$$,
  '22023','TASK_RELATION_INVALID','Sales Manager cannot relate precise receipt evidence');
select throws_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b42000-0000-0000-0000-000000000003','Hidden production',null,'normal',null,null,'production_package','f3b37000-0000-0000-0000-000000000001')$$,
  '22023','TASK_RELATION_INVALID','Sales Manager cannot infer production evidence');

select set_config('request.jwt.claim.sub','f3b00000-0000-0000-0000-000000000004',true);
select lives_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b42000-0000-0000-0000-000000000004','Finance receipt',null,'urgent','f3b20000-0000-0000-0000-000000000004',null,'payment_receipt','f3b35000-0000-0000-0000-000000000001')$$,
  'Finance can create receipt-related Task');
select throws_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b42000-0000-0000-0000-000000000005','Finance wrong assignee',null,'normal','f3b20000-0000-0000-0000-000000000006',null,'payment_receipt','f3b35000-0000-0000-0000-000000000001')$$,
  '22023','TASK_ASSIGNEE_INVALID','Finance cannot assign Salesperson');
select throws_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b42000-0000-0000-0000-000000000006','Finance production',null,'normal',null,null,'production_package','f3b37000-0000-0000-0000-000000000001')$$,
  '22023','TASK_RELATION_INVALID','Finance cannot infer production evidence');
select set_config('request.jwt.claim.sub','f3b00000-0000-0000-0000-000000000003',true);
select throws_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b42000-0000-0000-0000-000000000004','Finance receipt',null,'urgent','f3b20000-0000-0000-0000-000000000004',null,'payment_receipt','f3b35000-0000-0000-0000-000000000001')$$,
  '22023','TASK_NOT_FOUND','cross-role replay cannot reveal a finance-sensitive Task');

select set_config('request.jwt.claim.sub','f3b00000-0000-0000-0000-000000000005',true);
select lives_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b42000-0000-0000-0000-000000000007','Production package',null,'high','f3b20000-0000-0000-0000-000000000005',null,'production_package','f3b37000-0000-0000-0000-000000000001')$$,
  'Designer can create production-evidence Task');
select throws_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b42000-0000-0000-0000-000000000008','Designer receipt',null,'normal',null,null,'payment_receipt','f3b35000-0000-0000-0000-000000000001')$$,
  '22023','TASK_RELATION_INVALID','Designer cannot infer precise receipt evidence');

select set_config('request.jwt.claim.sub','f3b00000-0000-0000-0000-000000000006',true);
select lives_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b42000-0000-0000-0000-000000000009','My placement',null,'normal','f3b20000-0000-0000-0000-000000000006',null,'placement','f3b34000-0000-0000-0000-000000000001')$$,
  'Salesperson can create self-assigned Task on own Placement');
select throws_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b42000-0000-0000-0000-000000000010','Other placement',null,'normal','f3b20000-0000-0000-0000-000000000006',null,'placement','f3b34000-0000-0000-0000-000000000002')$$,
  '22023','TASK_RELATION_INVALID','Salesperson cannot create Task on another seller Placement');
select lives_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b42000-0000-0000-0000-000000000011','Unassigned justified','Needs manager routing')$$,
  'Salesperson may explicitly justify an unassigned Task');
select throws_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b42000-0000-0000-0000-000000000012','Unassigned unexplained')$$,
  '42501','NOT_AUTHORIZED','Salesperson unassigned unscoped Task requires justification');

select set_config('request.jwt.claim.sub','f3b00000-0000-0000-0000-000000000001',true);
select throws_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b42000-0000-0000-0000-000000000013','Inactive assignee',null,'normal','f3b20000-0000-0000-0000-000000000009')$$,
  '22023','TASK_ASSIGNEE_INVALID','inactive target Membership is rejected');
update public.profiles set status='archived'
where id='f3b00000-0000-0000-0000-000000000007';
select throws_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b42000-0000-0000-0000-000000000016','Inactive profile assignee',null,'normal','f3b20000-0000-0000-0000-000000000007')$$,
  '22023','TASK_ASSIGNEE_INVALID','active target Membership with inactive Profile is rejected');
select is((select pg_catalog.count(*) from public.task_operations
  where organization_id='f3b10000-0000-0000-0000-000000000001'
    and operation_id='f3b42000-0000-0000-0000-000000000016'),0::bigint,
  'inactive-Profile assignment failure does not consume the operation ID');
update public.profiles set status='active'
where id='f3b00000-0000-0000-0000-000000000007';
select throws_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b42000-0000-0000-0000-000000000014','Foreign assignee',null,'normal','f3b20000-0000-0000-0000-000000000010')$$,
  '22023','TASK_ASSIGNEE_INVALID','foreign target Membership is rejected indistinguishably');
select throws_ok($$select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b42000-0000-0000-0000-000000000015','Foreign relation',null,'normal',null,null,'campaign','f3b30000-0000-0000-0000-000000000002')$$,
  '22023','TASK_RELATION_INVALID','foreign relation is rejected indistinguishably');

-- Deliberate attention conversion and authoritative disappearance handling.
create temporary table f3b_attention as
select attention_key from public.get_operational_attention(
  'f3b10000-0000-0000-0000-000000000001',200
) where condition_code='organization_timezone_invalid';
select is((select count(*) from f3b_attention),1::bigint,
  'authoritative attention fixture exists');
create temporary table f3b_attention_task as
select * from public.create_task_from_attention(
  'f3b10000-0000-0000-0000-000000000001',
  'f3b43000-0000-0000-0000-000000000001',
  (select attention_key from f3b_attention),'Investigate timezone'
);
select is((select origin from public.tasks where id=(select task_id from f3b_attention_task)),
  'from_attention','attention workflow fixes origin');
select is((select source_attention_key from public.tasks where id=(select task_id from f3b_attention_task)),
  (select attention_key from f3b_attention),'exact authoritative attention key is stored');
select is((select related_entity_type from public.tasks where id=(select task_id from f3b_attention_task)),
  null::text,'system attention derives no fabricated relation');
select throws_ok(format($q$
  select * from public.create_task_from_attention(
    'f3b10000-0000-0000-0000-000000000001',
    'f3b43000-0000-0000-0000-000000000002',%L,'Duplicate')
$q$,(select attention_key from f3b_attention)),
  '55000','TASK_ATTENTION_ALREADY_ACTIVE','second active attention Task is rejected');
select is((select count(*) from public.tasks where source_attention_key=(select attention_key from f3b_attention) and status in ('open','in_progress')),
  1::bigint,'exactly one active attention Task exists');
select lives_ok(format($q$select * from public.complete_task('f3b10000-0000-0000-0000-000000000001',%L,'f3b43000-0000-0000-0000-000000000003')$q$,(select task_id from f3b_attention_task)),
  'attention Task can complete');
select lives_ok(format($q$
  select * from public.create_task_from_attention(
    'f3b10000-0000-0000-0000-000000000001',
    'f3b43000-0000-0000-0000-000000000004',%L,'Recurring attention')
$q$,(select attention_key from f3b_attention)),
  'terminal attention Task does not block a later Task');

update public.profiles set active_organization_id='f3b10000-0000-0000-0000-000000000004'
where id='f3b00000-0000-0000-0000-000000000001';
create temporary table f3b_vanishing_attention as
select attention_key from public.get_operational_attention(
  'f3b10000-0000-0000-0000-000000000004',200
) where condition_code='organization_timezone_invalid';
update public.organizations set timezone='America/New_York'
where id='f3b10000-0000-0000-0000-000000000004';
select throws_ok(format($q$
  select * from public.create_task_from_attention(
    'f3b10000-0000-0000-0000-000000000004',
    'f3b43000-0000-0000-0000-000000000005',%L,'Stale attention')
$q$,(select attention_key from f3b_vanishing_attention)),
  '55000','TASK_ATTENTION_NOT_AVAILABLE','disappeared attention is revalidated and rejected');
select is((select count(*) from public.task_operations where organization_id='f3b10000-0000-0000-0000-000000000004'),
  0::bigint,'disappeared attention consumes no operation evidence');
update public.profiles set active_organization_id='f3b10000-0000-0000-0000-000000000001'
where id='f3b00000-0000-0000-0000-000000000001';

-- Lifecycle and each editable field produce one minimal event.
create temporary table f3b_lifecycle as
select * from public.create_task(
  'f3b10000-0000-0000-0000-000000000001',
  'f3b44000-0000-0000-0000-000000000001','Lifecycle Task',
  'Original description','normal',null,null,'campaign',
  'f3b30000-0000-0000-0000-000000000001'
);
select lives_ok(format($q$select * from public.start_task('f3b10000-0000-0000-0000-000000000001',%L,'f3b44000-0000-0000-0000-000000000002')$q$,(select task_id from f3b_lifecycle)),'open to in_progress succeeds');
select lives_ok(format($q$select * from public.return_task_to_open('f3b10000-0000-0000-0000-000000000001',%L,'f3b44000-0000-0000-0000-000000000003')$q$,(select task_id from f3b_lifecycle)),'in_progress to open succeeds');
select lives_ok(format($q$select * from public.update_task_priority('f3b10000-0000-0000-0000-000000000001',%L,'f3b44000-0000-0000-0000-000000000004','urgent')$q$,(select task_id from f3b_lifecycle)),'priority change succeeds');
select lives_ok(format($q$select * from public.update_task_due_at('f3b10000-0000-0000-0000-000000000001',%L,'f3b44000-0000-0000-0000-000000000005','2030-05-05 17:00Z')$q$,(select task_id from f3b_lifecycle)),'due date set succeeds');
select lives_ok(format($q$select * from public.update_task_due_at('f3b10000-0000-0000-0000-000000000001',%L,'f3b44000-0000-0000-0000-000000000006',null)$q$,(select task_id from f3b_lifecycle)),'due date clear succeeds');
select lives_ok(format($q$select * from public.update_task_details('f3b10000-0000-0000-0000-000000000001',%L,'f3b44000-0000-0000-0000-000000000007',true,' Updated title ',true,'  ')$q$,(select task_id from f3b_lifecycle)),'title update and description clear succeed');
select lives_ok(format($q$select * from public.update_task_relation('f3b10000-0000-0000-0000-000000000001',%L,'f3b44000-0000-0000-0000-000000000008','placement','f3b34000-0000-0000-0000-000000000001')$q$,(select task_id from f3b_lifecycle)),'relation change succeeds');
select lives_ok(format($q$select * from public.assign_task('f3b10000-0000-0000-0000-000000000001',%L,'f3b44000-0000-0000-0000-000000000009','f3b20000-0000-0000-0000-000000000006')$q$,(select task_id from f3b_lifecycle)),'assignment succeeds');
select lives_ok(format($q$select * from public.assign_task('f3b10000-0000-0000-0000-000000000001',%L,'f3b44000-0000-0000-0000-000000000010',null)$q$,(select task_id from f3b_lifecycle)),'unassignment succeeds');
select lives_ok(format($q$select * from public.complete_task('f3b10000-0000-0000-0000-000000000001',%L,'f3b44000-0000-0000-0000-000000000011')$q$,(select task_id from f3b_lifecycle)),'open to completed succeeds');
select is((select status from public.tasks where id=(select task_id from f3b_lifecycle)),'completed','completion final status is exact');
select ok((select completed_at is not null and canceled_at is null from public.tasks where id=(select task_id from f3b_lifecycle)),'completion timestamps are invariant-safe');
select is((select count(*) from public.task_events where task_id=(select task_id from f3b_lifecycle)),11::bigint,'eleven first successes produce eleven events');
select is((select count(*) from public.task_operations where task_id=(select task_id from f3b_lifecycle)),11::bigint,'each event has one immutable operation row');
select results_eq(format($q$select event_type from public.task_events where task_id=%L order by ctid$q$,(select task_id from f3b_lifecycle)),
  $$values ('created'::text),('started'),('returned_to_open'),('priority_changed'),('due_date_changed'),('due_date_changed'),('details_updated'),('relation_changed'),('reassigned'),('reassigned'),('completed')$$,
  'event taxonomy and serialized sequence are exact');
select is((select previous_values from public.task_events where task_id=(select task_id from f3b_lifecycle) and event_type='priority_changed'),'{"priority":"normal"}'::jsonb,'priority previous payload is minimal');
select is((select new_values from public.task_events where task_id=(select task_id from f3b_lifecycle) and event_type='priority_changed'),'{"priority":"urgent"}'::jsonb,'priority new payload is minimal');
select is((select previous_values from public.task_events where task_id=(select task_id from f3b_lifecycle) and event_type='details_updated'),'{"title":"Lifecycle Task","description":"Original description"}'::jsonb,'details previous payload contains only changed fields');
select is((select new_values from public.task_events where task_id=(select task_id from f3b_lifecycle) and event_type='details_updated'),'{"title":"Updated title","description":null}'::jsonb,'details new payload contains canonical changed fields');

select throws_ok(format($q$select * from public.start_task('f3b10000-0000-0000-0000-000000000001',%L,'f3b44000-0000-0000-0000-000000000012')$q$,(select task_id from f3b_lifecycle)),'55000','TASK_TERMINAL','terminal Task cannot start');
select throws_ok(format($q$select * from public.assign_task('f3b10000-0000-0000-0000-000000000001',%L,'f3b44000-0000-0000-0000-000000000013','f3b20000-0000-0000-0000-000000000006')$q$,(select task_id from f3b_lifecycle)),'55000','TASK_TERMINAL','terminal Task cannot be assigned');
select throws_ok(format($q$select * from public.update_task_due_at('f3b10000-0000-0000-0000-000000000001',%L,'f3b44000-0000-0000-0000-000000000014',now())$q$,(select task_id from f3b_lifecycle)),'55000','TASK_TERMINAL','terminal Task due date is immutable');
select throws_ok(format($q$select * from public.update_task_priority('f3b10000-0000-0000-0000-000000000001',%L,'f3b44000-0000-0000-0000-000000000015','high')$q$,(select task_id from f3b_lifecycle)),'55000','TASK_TERMINAL','terminal Task priority is immutable');
select throws_ok(format($q$select * from public.update_task_details('f3b10000-0000-0000-0000-000000000001',%L,'f3b44000-0000-0000-0000-000000000016',true,'No',false,null)$q$,(select task_id from f3b_lifecycle)),'55000','TASK_TERMINAL','terminal Task details are immutable');
select throws_ok(format($q$select * from public.update_task_relation('f3b10000-0000-0000-0000-000000000001',%L,'f3b44000-0000-0000-0000-000000000017',null,null)$q$,(select task_id from f3b_lifecycle)),'55000','TASK_TERMINAL','terminal Task relation is immutable');
select is((select count(*) from public.task_events where task_id=(select task_id from f3b_lifecycle)),11::bigint,'failed terminal edits append no events');

-- Invalid transitions, cancellation, no-change policy, cross-Task operation use.
create temporary table f3b_other as select * from public.create_task('f3b10000-0000-0000-0000-000000000001','f3b45000-0000-0000-0000-000000000001','Other Task');
select throws_ok(format($q$select * from public.return_task_to_open('f3b10000-0000-0000-0000-000000000001',%L,'f3b45000-0000-0000-0000-000000000002')$q$,(select task_id from f3b_other)),'55000','TASK_INVALID_TRANSITION','open cannot return to open');
select throws_ok(format($q$select * from public.update_task_priority('f3b10000-0000-0000-0000-000000000001',%L,'f3b45000-0000-0000-0000-000000000003','normal')$q$,(select task_id from f3b_other)),'55000','TASK_NO_CHANGE','priority no-op is deterministic');
select throws_ok(format($q$select * from public.assign_task('f3b10000-0000-0000-0000-000000000001',%L,'f3b45000-0000-0000-0000-000000000004',null)$q$,(select task_id from f3b_other)),'55000','TASK_NO_CHANGE','assignment no-op is deterministic');
select throws_ok(format($q$select * from public.update_task_due_at('f3b10000-0000-0000-0000-000000000001',%L,'f3b45000-0000-0000-0000-000000000005',null)$q$,(select task_id from f3b_other)),'55000','TASK_NO_CHANGE','due date no-op is deterministic');
select lives_ok(format($q$select * from public.update_task_priority('f3b10000-0000-0000-0000-000000000001',%L,'f3b45000-0000-0000-0000-000000000006','high')$q$,(select task_id from f3b_other)),'first Task uses edit operation');
select throws_ok(format($q$select * from public.update_task_priority('f3b10000-0000-0000-0000-000000000001',%L,'f3b45000-0000-0000-0000-000000000006','high')$q$,(select task_id from f3b_created)),'55000','TASK_OPERATION_CONFLICT','same operation cannot cross Tasks');
select lives_ok(format($q$select * from public.cancel_task('f3b10000-0000-0000-0000-000000000001',%L,'f3b45000-0000-0000-0000-000000000007')$q$,(select task_id from f3b_other)),'open to canceled succeeds');
select ok((select canceled_at is not null and completed_at is null from public.tasks where id=(select task_id from f3b_other)),'cancellation timestamps are invariant-safe');

-- Exact immutable evidence and no global audit noise.
select throws_ok(format($q$update public.task_operations set operation_type='cancel_task' where organization_id='f3b10000-0000-0000-0000-000000000001' and operation_id=%L$q$,'f3b41000-0000-0000-0000-000000000001'),
  '55000','TASK_OPERATION_IMMUTABLE','Task operation UPDATE is rejected');
select throws_ok($$delete from public.task_operations where organization_id='f3b10000-0000-0000-0000-000000000001' and operation_id='f3b41000-0000-0000-0000-000000000001'$$,
  '55000','TASK_OPERATION_IMMUTABLE','Task operation DELETE is rejected');
select is((select count(*) from public.audit_events where entity_type='task'),0::bigint,
  'Task commands do not duplicate evidence into general audit events');
select policies_are('storage','objects',array['artwork_asset_intakes_exact_insert'],
  'Storage policy inventory remains unchanged');

select * from finish();
rollback;

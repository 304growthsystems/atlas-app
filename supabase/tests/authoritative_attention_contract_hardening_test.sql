begin;
create extension if not exists pgtap;
select no_plan();

select has_column('public', 'tasks', 'sensitivity',
  'Tasks have an authoritative sensitivity classification');
select col_not_null('public', 'tasks', 'sensitivity',
  'Task sensitivity is required');
select has_function('public', 'get_command_center_operational_attention',
  array['uuid','integer'], 'workflow Command Center contract exists');
select has_function('public', 'get_command_center_service_attention',
  array['uuid','integer'], 'Service Command Center contract exists');
select has_function('public', 'get_command_center_task_follow_up',
  array['uuid','integer'], 'Task Command Center contract exists');
select has_function('public', 'get_secure_tasks', array['uuid','text','integer'],
  'sensitivity-aware Task list exists');
select function_privs_are('public', 'get_tasks', array['uuid','text','integer'],
  'authenticated', array['EXECUTE'],
  'legacy Task signature remains as a sensitivity-aware facade');
select function_privs_are('public', 'get_task_operational_follow_up',
  array['uuid','integer'], 'authenticated', array['EXECUTE'],
  'legacy Task follow-up signature remains as a sensitivity-aware facade');
select function_privs_are('public', 'get_service_operational_attention',
  array['uuid','integer'], 'authenticated', array['EXECUTE'],
  'legacy Service signature remains as a sensitivity-aware facade');
select function_privs_are('public', 'get_tasks_unclassified_internal',
  array['uuid','text','integer'], 'authenticated', array[]::text[],
  'unclassified Task implementation is private');
select function_privs_are('public', 'get_secure_tasks',
  array['uuid','text','integer'], 'authenticated', array['EXECUTE'],
  'authenticated users receive only sensitivity-aware Tasks');
select has_index('public', 'tasks',
  'tasks_one_active_attention_family_per_org_idx',
  'active attention Task uniqueness follows the stable condition family');

insert into auth.users(
  id,email,encrypted_password,raw_user_meta_data,created_at,updated_at
) values
 ('ac100000-0000-4000-8000-000000000001','owner-ac@example.com','x','{}',now(),now()),
 ('ac100000-0000-4000-8000-000000000002','manager-ac@example.com','x','{}',now(),now()),
 ('ac100000-0000-4000-8000-000000000003','foreign-ac@example.com','x','{}',now(),now());

insert into public.organizations(id,name,status,timezone) values
 ('ac200000-0000-4000-8000-000000000001','Attention Primary','active','Pacific/Kiritimati'),
 ('ac200000-0000-4000-8000-000000000002','Attention Foreign','active','UTC');

insert into public.profiles(
  id,display_name,normalized_email,active_organization_id,status
) values
 ('ac100000-0000-4000-8000-000000000001','Attention Owner','owner-ac@example.com','ac200000-0000-4000-8000-000000000001','active'),
 ('ac100000-0000-4000-8000-000000000002','Attention Manager','manager-ac@example.com','ac200000-0000-4000-8000-000000000001','active'),
 ('ac100000-0000-4000-8000-000000000003','Foreign Owner','foreign-ac@example.com','ac200000-0000-4000-8000-000000000002','active');

insert into public.organization_memberships(
  id,organization_id,user_id,role,status
) values
 ('ac300000-0000-4000-8000-000000000001','ac200000-0000-4000-8000-000000000001','ac100000-0000-4000-8000-000000000001','owner','active'),
 ('ac300000-0000-4000-8000-000000000002','ac200000-0000-4000-8000-000000000001','ac100000-0000-4000-8000-000000000002','sales_manager','active'),
 ('ac300000-0000-4000-8000-000000000003','ac200000-0000-4000-8000-000000000002','ac100000-0000-4000-8000-000000000003','owner','active');

insert into public.campaigns(
  id,organization_id,name,territory,product_type,currency,
  publication_date,sales_deadline,artwork_deadline,proof_deadline,print_deadline,
  mailing_quantity,estimated_printing_cost_cents,estimated_postage_cost_cents,
  configured_slot_count,standard_slot_price_cents,
  category_exclusivity_enabled,status
) values
 ('ac400000-0000-4000-8000-000000000001','ac200000-0000-4000-8000-000000000001',
  'Local Date Campaign','North','Postcard','USD',
  (statement_timestamp() at time zone 'Pacific/Kiritimati')::date + 7,
  current_date-30,current_date-20,current_date-10,current_date-5,
  1000,100,100,1,100,false,'sent_to_printer');

insert into public.tasks(
  id,organization_id,title,status,priority,assignee_membership_id,
  created_by_membership_id,due_at,related_entity_type,related_entity_id,
  origin,source_attention_key
) values (
  'ac500000-0000-4000-8000-000000000001',
  'ac200000-0000-4000-8000-000000000001',
  'Owner-only launch detail', 'open', 'urgent',
  'ac300000-0000-4000-8000-000000000001',
  'ac300000-0000-4000-8000-000000000001', null,
  'campaign','ac400000-0000-4000-8000-000000000001',
  'from_attention',
  'oa1_' || encode(digest(convert_to(jsonb_build_array(
    'oa1','ac200000-0000-4000-8000-000000000001',
    'campaign_mailing_record_upcoming','campaign',
    'ac400000-0000-4000-8000-000000000001'
  )::text,'UTF8'),'sha256'),'hex')
);

select is((select sensitivity from public.tasks
  where id='ac500000-0000-4000-8000-000000000001'), 'restricted',
  'current human-authored Task writes classify fail closed');

select throws_ok($$
  update public.tasks set sensitivity='operational'
  where id='ac500000-0000-4000-8000-000000000001'
$$, '55000', 'TASK_SENSITIVITY_IMMUTABLE',
  'Task sensitivity cannot be downgraded after creation');

set local role authenticated;
select set_config('request.jwt.claim.sub','ac100000-0000-4000-8000-000000000001',true);

select is((select title from public.get_secure_tasks(
  'ac200000-0000-4000-8000-000000000001','active',100
) where task_id='ac500000-0000-4000-8000-000000000001'),
  'Owner-only launch detail', 'Owner sees authorized restricted Task content');

select is((select count(*) from public.get_command_center_operational_attention(
  'ac200000-0000-4000-8000-000000000001',100
) where condition_code='campaign_production_blocked'
    and urgency_window='immediate' and not can_act), 1::bigint,
  'a sent Campaign without valid package lineage fails closed before scheduled mailing attention');

select matches((select navigation_key
  from public.get_command_center_operational_attention(
    'ac200000-0000-4000-8000-000000000001',100
  ) where condition_code='campaign_production_blocked'),
  '^ccn1_[0-9a-f]{64}$',
  'navigation uses an opaque presentation-safe reference');

select throws_ok($$select *
  from public.resolve_command_center_artwork_navigation(
    'ac200000-0000-4000-8000-000000000001','not-a-navigation-reference'
  )$$, '22023', 'COMMAND_CENTER_NAVIGATION_INVALID',
  'malformed navigation references fail closed');

select ok((select evaluation_complete and not no_visible_attention
  from public.get_command_center_evaluation(
    'ac200000-0000-4000-8000-000000000001',100
  )), 'one authoritative evaluation confirms the visible queue is complete and nonempty');

select is((select count(distinct correlation_key) from (
  select correlation_key from public.get_command_center_operational_attention(
    'ac200000-0000-4000-8000-000000000001',100)
  where condition_code='campaign_mailing_record_upcoming'
  union all
  select correlation_key from public.get_command_center_task_follow_up(
    'ac200000-0000-4000-8000-000000000001',100)
  where task_id='ac500000-0000-4000-8000-000000000001'
) as correlated), 1::bigint,
  'workflow condition and its durable Task share one opaque correlation');

reset role;
select throws_ok($$
  insert into public.tasks(
    id,organization_id,title,status,priority,created_by_membership_id,
    related_entity_type,related_entity_id,origin,source_attention_key
  ) values (
    'ac500000-0000-4000-8000-000000000002',
    'ac200000-0000-4000-8000-000000000001','Duplicate urgency handoff',
    'open','normal','ac300000-0000-4000-8000-000000000001',
    'campaign','ac400000-0000-4000-8000-000000000001','from_attention',
    'oa1_' || encode(digest(convert_to(jsonb_build_array(
      'oa1','ac200000-0000-4000-8000-000000000001',
      'campaign_mailing_record_overdue','campaign',
      'ac400000-0000-4000-8000-000000000001'
    )::text,'UTF8'),'sha256'),'hex')
  )
$$, '55000', 'TASK_ATTENTION_ALREADY_ACTIVE',
  'urgency transitions cannot create a second active Task for one condition family');

update public.tasks set title='private-owner@example.com'
where id='ac500000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config('request.jwt.claim.sub','ac100000-0000-4000-8000-000000000001',true);
select is((select title from public.get_command_center_task_follow_up(
  'ac200000-0000-4000-8000-000000000001',100
) where task_id='ac500000-0000-4000-8000-000000000001'),
  'Restricted Task follow-up',
  'unsafe Task titles are redacted even for otherwise authorized readers');

select set_config('request.jwt.claim.sub','ac100000-0000-4000-8000-000000000002',true);
select is((select title from public.get_secure_tasks(
  'ac200000-0000-4000-8000-000000000001','active',100
) where task_id='ac500000-0000-4000-8000-000000000001'),
  'Restricted Task', 'non-lineage Manager receives fixed Task-list redaction');
select is((select title from public.get_command_center_task_follow_up(
  'ac200000-0000-4000-8000-000000000001',100
) where task_id='ac500000-0000-4000-8000-000000000001'),
  'Restricted Task follow-up',
  'non-lineage Manager receives fixed Command Center redaction');
select ok((select title_redacted from public.get_command_center_task_follow_up(
  'ac200000-0000-4000-8000-000000000001',100
) where task_id='ac500000-0000-4000-8000-000000000001'),
  'redacted Task content is explicitly classified in the DTO');

reset role;
update public.campaigns set publication_date =
  (statement_timestamp() at time zone 'Pacific/Kiritimati')::date + 8
where id='ac400000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config('request.jwt.claim.sub','ac100000-0000-4000-8000-000000000001',true);
select is((select count(*) from public.get_command_center_operational_attention(
  'ac200000-0000-4000-8000-000000000001',100
) where condition_code='campaign_mailing_record_upcoming'), 0::bigint,
  'eight organization-local days is outside the bounded upcoming window');

reset role;
update public.organizations set timezone='Not/A_Timezone'
where id='ac200000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config('request.jwt.claim.sub','ac100000-0000-4000-8000-000000000002',true);
select is((select count(*) from public.get_command_center_operational_attention(
  'ac200000-0000-4000-8000-000000000001',100
) where condition_code='organization_timezone_invalid' and not can_act),
  1::bigint, 'non-supervisor receives one coarse timezone blocker');

select set_config('request.jwt.claim.sub','ac100000-0000-4000-8000-000000000003',true);
select throws_ok($$select * from public.get_command_center_operational_attention(
  'ac200000-0000-4000-8000-000000000001',100)$$,
  '42501','NOT_AUTHORIZED','foreign selected Organization cannot query attention');

select * from finish();
rollback;

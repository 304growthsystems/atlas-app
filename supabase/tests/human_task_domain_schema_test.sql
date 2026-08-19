begin;
create extension if not exists pgtap;
select no_plan();

-- Exact Human Task and immutable event catalogs.
select has_table('public', 'tasks', 'Human Task table exists');
select has_table('public', 'task_events', 'Task event evidence table exists');
select columns_are(
  'public', 'tasks',
  array[
    'id', 'organization_id', 'title', 'description', 'status', 'priority',
    'assignee_membership_id', 'created_by_membership_id', 'due_at',
    'completed_at', 'canceled_at', 'related_entity_type',
    'related_entity_id', 'origin', 'source_attention_key', 'created_at',
    'updated_at', 'sensitivity'
  ],
  'Task columns and order are exact'
);
select columns_are(
  'public', 'task_events',
  array[
    'id', 'organization_id', 'task_id', 'actor_membership_id',
    'event_type', 'previous_values', 'new_values', 'created_at'
  ],
  'Task event columns and order are exact'
);
select is(
  (
    select pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'name', attribute.attname,
        'type', pg_catalog.format_type(attribute.atttypid, attribute.atttypmod),
        'not_null', attribute.attnotnull,
        'default', coalesce(
          pg_catalog.pg_get_expr(definition.adbin, definition.adrelid), ''
        )
      ) order by attribute.attnum
    )
    from pg_catalog.pg_attribute as attribute
    left join pg_catalog.pg_attrdef as definition
      on definition.adrelid = attribute.attrelid
      and definition.adnum = attribute.attnum
    where attribute.attrelid = 'public.tasks'::regclass
      and attribute.attnum > 0
      and not attribute.attisdropped
  ),
  '[
    {"name":"id","type":"uuid","not_null":true,"default":"gen_random_uuid()"},
    {"name":"organization_id","type":"uuid","not_null":true,"default":""},
    {"name":"title","type":"text","not_null":true,"default":""},
    {"name":"description","type":"text","not_null":false,"default":""},
    {"name":"status","type":"text","not_null":true,"default":"''open''::text"},
    {"name":"priority","type":"text","not_null":true,"default":"''normal''::text"},
    {"name":"assignee_membership_id","type":"uuid","not_null":false,"default":""},
    {"name":"created_by_membership_id","type":"uuid","not_null":true,"default":""},
    {"name":"due_at","type":"timestamp with time zone","not_null":false,"default":""},
    {"name":"completed_at","type":"timestamp with time zone","not_null":false,"default":""},
    {"name":"canceled_at","type":"timestamp with time zone","not_null":false,"default":""},
    {"name":"related_entity_type","type":"text","not_null":false,"default":""},
    {"name":"related_entity_id","type":"uuid","not_null":false,"default":""},
    {"name":"origin","type":"text","not_null":true,"default":""},
    {"name":"source_attention_key","type":"text","not_null":false,"default":""},
    {"name":"created_at","type":"timestamp with time zone","not_null":true,"default":"transaction_timestamp()"},
    {"name":"updated_at","type":"timestamp with time zone","not_null":true,"default":"transaction_timestamp()"},
    {"name":"sensitivity","type":"text","not_null":true,"default":"''restricted''::text"}
  ]'::jsonb,
  'Task types nullability and defaults are exact'
);
select is(
  (
    select pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'name', attribute.attname,
        'type', pg_catalog.format_type(attribute.atttypid, attribute.atttypmod),
        'not_null', attribute.attnotnull,
        'default', coalesce(
          pg_catalog.pg_get_expr(definition.adbin, definition.adrelid), ''
        )
      ) order by attribute.attnum
    )
    from pg_catalog.pg_attribute as attribute
    left join pg_catalog.pg_attrdef as definition
      on definition.adrelid = attribute.attrelid
      and definition.adnum = attribute.attnum
    where attribute.attrelid = 'public.task_events'::regclass
      and attribute.attnum > 0
      and not attribute.attisdropped
  ),
  '[
    {"name":"id","type":"uuid","not_null":true,"default":"gen_random_uuid()"},
    {"name":"organization_id","type":"uuid","not_null":true,"default":""},
    {"name":"task_id","type":"uuid","not_null":true,"default":""},
    {"name":"actor_membership_id","type":"uuid","not_null":true,"default":""},
    {"name":"event_type","type":"text","not_null":true,"default":""},
    {"name":"previous_values","type":"jsonb","not_null":false,"default":""},
    {"name":"new_values","type":"jsonb","not_null":false,"default":""},
    {"name":"created_at","type":"timestamp with time zone","not_null":true,"default":"transaction_timestamp()"}
  ]'::jsonb,
  'Task event types nullability and defaults are exact'
);
select is(
  (select array_agg(conname::text order by conname)
   from pg_catalog.pg_constraint
   where conrelid = 'public.tasks'::regclass and contype = 'p'),
  array['tasks_pkey']::text[],
  'Task primary key is exact'
);
select is(
  (select array_agg(conname::text order by conname)
   from pg_catalog.pg_constraint
   where conrelid = 'public.task_events'::regclass and contype = 'p'),
  array['task_events_pkey']::text[],
  'Task event primary key is exact'
);
select is(
  (select array_agg(conname::text order by conname)
   from pg_catalog.pg_constraint
   where conrelid = 'public.tasks'::regclass and contype = 'u'),
  array['tasks_organization_id_key']::text[],
  'Task has the exact tenant-safe event-parent key'
);

select fk_ok('public', 'tasks', array['organization_id'],
  'public', 'organizations', array['id'], 'Task organization FK is exact');
select fk_ok(
  'public', 'tasks',
  array['organization_id', 'created_by_membership_id'],
  'public', 'organization_memberships', array['organization_id', 'id'],
  'Task creator lineage is tenant-safe'
);
select fk_ok(
  'public', 'tasks',
  array['organization_id', 'assignee_membership_id'],
  'public', 'organization_memberships', array['organization_id', 'id'],
  'Task assignee lineage is tenant-safe'
);
select fk_ok('public', 'task_events', array['organization_id'],
  'public', 'organizations', array['id'], 'Task event organization FK is exact');
select fk_ok(
  'public', 'task_events', array['organization_id', 'task_id'],
  'public', 'tasks', array['organization_id', 'id'],
  'Task event parent lineage is tenant-safe'
);
select fk_ok(
  'public', 'task_events', array['organization_id', 'actor_membership_id'],
  'public', 'organization_memberships', array['organization_id', 'id'],
  'Task event actor lineage is tenant-safe'
);

-- Exact indexes and documented queue/FK purposes.
select is(
  (select array_agg(indexname::text order by indexname)
   from pg_catalog.pg_indexes
   where schemaname = 'public' and tablename = 'tasks'),
  array[
    'tasks_one_active_attention_condition_per_org_idx',
    'tasks_one_active_attention_family_per_org_idx',
    'tasks_one_active_service_occurrence_per_org_idx',
    'tasks_organization_active_due_idx',
    'tasks_organization_assignee_status_due_idx',
    'tasks_organization_created_at_idx',
    'tasks_organization_creator_idx',
    'tasks_organization_id_key',
    'tasks_organization_related_entity_idx',
    'tasks_pkey'
  ]::text[],
  'Task index inventory is exact'
);
select is(
  (select array_agg(indexname::text order by indexname)
   from pg_catalog.pg_indexes
   where schemaname = 'public' and tablename = 'task_events'),
  array[
    'task_events_organization_actor_idx',
    'task_events_organization_task_created_at_idx',
    'task_events_organization_task_id_key',
    'task_events_pkey'
  ]::text[],
  'Task event index inventory is exact'
);
select is(
  (select pg_catalog.pg_get_expr(index_row.indpred, index_row.indrelid)
   from pg_catalog.pg_index as index_row
   where index_row.indexrelid =
     'public.tasks_organization_active_due_idx'::regclass),
  '(status = ANY (ARRAY[''open''::text, ''in_progress''::text]))',
  'organization due queue is partial to active Tasks'
);
select is(
  (select pg_catalog.pg_get_expr(index_row.indpred, index_row.indrelid)
   from pg_catalog.pg_index as index_row
   where index_row.indexrelid =
     'public.tasks_organization_related_entity_idx'::regclass),
  '(related_entity_type IS NOT NULL)',
  'related-entity lookup excludes unrelated Tasks'
);
select is(
  (select count(*)::integer
   from pg_catalog.pg_indexes as index_row
   where index_row.schemaname = 'public'
     and index_row.tablename in ('tasks', 'task_events')
     and pg_catalog.obj_description(
       (pg_catalog.quote_ident(index_row.schemaname) || '.' ||
        pg_catalog.quote_ident(index_row.indexname))::regclass,
       'pg_class'
     ) is not null),
  14,
  'every Task-domain index documents its purpose'
);

-- Internal table and immutable-helper security boundary.
select is(
  (select pg_catalog.pg_get_userbyid(relowner)
   from pg_catalog.pg_class where oid = 'public.tasks'::regclass),
  'postgres', 'Task table owner is postgres'
);
select is(
  (select pg_catalog.pg_get_userbyid(relowner)
   from pg_catalog.pg_class where oid = 'public.task_events'::regclass),
  'postgres', 'Task event table owner is postgres'
);
select ok((select relrowsecurity from pg_catalog.pg_class
  where oid = 'public.tasks'::regclass), 'Task RLS is enabled');
select ok((select relrowsecurity from pg_catalog.pg_class
  where oid = 'public.task_events'::regclass), 'Task event RLS is enabled');
select policies_are('public', 'tasks', array[]::text[], 'Task table has zero policies');
select policies_are('public', 'task_events', array[]::text[], 'Task event table has zero policies');
select ok(not pg_catalog.has_table_privilege(
  'public', 'public.tasks',
  'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'
), 'PUBLIC has zero Task privileges');
select ok(not pg_catalog.has_table_privilege(
  'public', 'public.task_events',
  'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'
), 'PUBLIC has zero Task event privileges');
select table_privs_are('public', 'tasks', 'anon', array[]::text[],
  'anon has zero Task privileges');
select table_privs_are('public', 'tasks', 'authenticated', array[]::text[],
  'authenticated has zero Task privileges');
select table_privs_are('public', 'tasks', 'service_role', array[]::text[],
  'service role has zero Task privileges');
select table_privs_are('public', 'task_events', 'anon', array[]::text[],
  'anon has zero Task event privileges');
select table_privs_are('public', 'task_events', 'authenticated', array[]::text[],
  'authenticated has zero Task event privileges');
select table_privs_are('public', 'task_events', 'service_role', array[]::text[],
  'service role has zero Task event privileges');
select has_function('public', 'reject_task_event_mutation', array[]::text[],
  'Task event immutability helper exists');
select function_returns('public', 'reject_task_event_mutation',
  array[]::text[], 'trigger', 'immutability helper returns trigger');
select function_lang_is('public', 'reject_task_event_mutation',
  array[]::text[], 'plpgsql', 'immutability helper uses plpgsql');
select ok(not (select prosecdef from pg_catalog.pg_proc
  where oid = 'public.reject_task_event_mutation()'::regprocedure),
  'immutability helper is SECURITY INVOKER');
select is((select pg_catalog.pg_get_userbyid(proowner)
  from pg_catalog.pg_proc
  where oid = 'public.reject_task_event_mutation()'::regprocedure),
  'postgres', 'immutability helper owner is postgres');
select is((select proconfig from pg_catalog.pg_proc
  where oid = 'public.reject_task_event_mutation()'::regprocedure),
  array['search_path=""']::text[], 'immutability helper has empty search path');
select function_privs_are('public', 'reject_task_event_mutation',
  array[]::text[], 'anon', array[]::text[],
  'anon cannot execute immutability helper');
select function_privs_are('public', 'reject_task_event_mutation',
  array[]::text[], 'authenticated', array[]::text[],
  'authenticated cannot execute immutability helper');
select function_privs_are('public', 'reject_task_event_mutation',
  array[]::text[], 'service_role', array[]::text[],
  'service role cannot execute immutability helper');
select ok(not pg_catalog.has_function_privilege(
  'public', 'public.reject_task_event_mutation()', 'EXECUTE'
), 'PUBLIC cannot execute immutability helper');
select trigger_is(
  'public', 'task_events', 'task_events_reject_mutation',
  'public', 'reject_task_event_mutation',
  'Task event immutable trigger is installed'
);
select trigger_is(
  'public', 'tasks', 'tasks_set_updated_at',
  'public', 'set_updated_at', 'Task updated-at trigger is installed'
);
select is(
  (select array_agg(trigger_row.tgname::text order by trigger_row.tgname)
   from pg_catalog.pg_trigger as trigger_row
   where trigger_row.tgrelid = 'public.tasks'::regclass
     and not trigger_row.tgisinternal),
  array['tasks_enforce_sensitivity','tasks_guard_service_occurrence_lineage','tasks_set_updated_at']::text[],
  'Task table has timestamp, sensitivity, and service-occurrence-lineage guards'
);
select policies_are(
  'storage', 'objects', array['artwork_asset_intakes_exact_insert'],
  'Storage policy inventory is unchanged'
);

-- Privileged, rolled-back organization and Membership fixtures.
insert into auth.users(
  id, email, encrypted_password, raw_user_meta_data, created_at, updated_at
) values
  ('f3a00000-0000-0000-0000-000000000001', 'f3a-owner@example.com', 'x', '{}', pg_catalog.now(), pg_catalog.now()),
  ('f3a00000-0000-0000-0000-000000000002', 'f3a-foreign@example.com', 'x', '{}', pg_catalog.now(), pg_catalog.now()),
  ('f3a00000-0000-0000-0000-000000000003', 'f3a-inactive@example.com', 'x', '{}', pg_catalog.now(), pg_catalog.now());
insert into public.organizations(id, name, status) values
  ('f3a10000-0000-0000-0000-000000000001', 'F3A Primary', 'active'),
  ('f3a10000-0000-0000-0000-000000000002', 'F3A Foreign', 'active');
insert into public.organization_memberships(
  id, organization_id, user_id, role, status
) values
  ('f3a20000-0000-0000-0000-000000000001', 'f3a10000-0000-0000-0000-000000000001', 'f3a00000-0000-0000-0000-000000000001', 'owner', 'active'),
  ('f3a20000-0000-0000-0000-000000000002', 'f3a10000-0000-0000-0000-000000000002', 'f3a00000-0000-0000-0000-000000000002', 'owner', 'active'),
  ('f3a20000-0000-0000-0000-000000000003', 'f3a10000-0000-0000-0000-000000000001', 'f3a00000-0000-0000-0000-000000000003', 'salesperson', 'archived');

-- Exact status, priority, and origin vocabularies.
select lives_ok($$
  insert into public.tasks(
    id, organization_id, title, status, priority,
    created_by_membership_id, completed_at, canceled_at, origin
  ) values
    ('f3a30000-0000-0000-0000-000000000001', 'f3a10000-0000-0000-0000-000000000001', 'Open task', 'open', 'normal', 'f3a20000-0000-0000-0000-000000000001', null, null, 'manual'),
    ('f3a30000-0000-0000-0000-000000000002', 'f3a10000-0000-0000-0000-000000000001', 'In progress task', 'in_progress', 'high', 'f3a20000-0000-0000-0000-000000000001', null, null, 'automation_handoff'),
    ('f3a30000-0000-0000-0000-000000000003', 'f3a10000-0000-0000-0000-000000000001', 'Completed task', 'completed', 'urgent', 'f3a20000-0000-0000-0000-000000000001', pg_catalog.now(), null, 'manual'),
    ('f3a30000-0000-0000-0000-000000000004', 'f3a10000-0000-0000-0000-000000000001', 'Canceled task', 'canceled', 'normal', 'f3a20000-0000-0000-0000-000000000001', null, pg_catalog.now(), 'manual')
$$, 'all four statuses and all three priorities are accepted');

-- The literal key proves the database shape rather than a client-side helper.
select lives_ok($$
  insert into public.tasks(
    id, organization_id, title, created_by_membership_id,
    origin, source_attention_key
  ) values (
    'f3a30000-0000-0000-0000-000000000005',
    'f3a10000-0000-0000-0000-000000000001',
    'Attention task',
    'f3a20000-0000-0000-0000-000000000001',
    'from_attention',
    'oa1_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
  )
$$, 'legacy origins and valid attention lineage are accepted');
select throws_ok($$insert into public.tasks(organization_id,title,status,created_by_membership_id,origin) values('f3a10000-0000-0000-0000-000000000001','Invalid status','blocked','f3a20000-0000-0000-0000-000000000001','manual')$$,
  '23514', null, 'unknown Task status is rejected');
select throws_ok($$insert into public.tasks(organization_id,title,priority,created_by_membership_id,origin) values('f3a10000-0000-0000-0000-000000000001','Invalid priority','low','f3a20000-0000-0000-0000-000000000001','manual')$$,
  '23514', null, 'unknown Task priority is rejected');
select throws_ok($$insert into public.tasks(organization_id,title,created_by_membership_id,origin) values('f3a10000-0000-0000-0000-000000000001','Invalid origin','f3a20000-0000-0000-0000-000000000001','derived')$$,
  '23514', null, 'unknown Task origin is rejected');
select is((select status from public.tasks where id = 'f3a30000-0000-0000-0000-000000000001'),
  'open', 'Task status defaults to open');
select is((select priority from public.tasks where id = 'f3a30000-0000-0000-0000-000000000001'),
  'normal', 'Task priority defaults to normal');

-- Safe, canonical Task wording.
select lives_ok($$insert into public.tasks(organization_id,title,description,created_by_membership_id,origin) values('f3a10000-0000-0000-0000-000000000001',repeat('T',200),repeat('D',4000),'f3a20000-0000-0000-0000-000000000001','manual')$$,
  'maximum title and description lengths are accepted');
select throws_ok($$insert into public.tasks(organization_id,title,created_by_membership_id,origin) values('f3a10000-0000-0000-0000-000000000001','','f3a20000-0000-0000-0000-000000000001','manual')$$,
  '23514', null, 'empty title is rejected');
select throws_ok($$insert into public.tasks(organization_id,title,created_by_membership_id,origin) values('f3a10000-0000-0000-0000-000000000001','   ','f3a20000-0000-0000-0000-000000000001','manual')$$,
  '23514', null, 'blank title is rejected');
select throws_ok($$insert into public.tasks(organization_id,title,created_by_membership_id,origin) values('f3a10000-0000-0000-0000-000000000001',repeat('T',201),'f3a20000-0000-0000-0000-000000000001','manual')$$,
  '23514', null, 'oversized title is rejected');
select throws_ok($$insert into public.tasks(organization_id,title,created_by_membership_id,origin) values('f3a10000-0000-0000-0000-000000000001',E'Unsafe\nTitle','f3a20000-0000-0000-0000-000000000001','manual')$$,
  '23514', null, 'title control characters are rejected');
select throws_ok($$insert into public.tasks(organization_id,title,created_by_membership_id,origin) values('f3a10000-0000-0000-0000-000000000001','<Unsafe>','f3a20000-0000-0000-0000-000000000001','manual')$$,
  '23514', null, 'title HTML delimiters are rejected');
select throws_ok($$insert into public.tasks(organization_id,title,description,created_by_membership_id,origin) values('f3a10000-0000-0000-0000-000000000001','Safe title','', 'f3a20000-0000-0000-0000-000000000001','manual')$$,
  '23514', null, 'stored empty description is rejected instead of duplicating NULL');
select throws_ok($$insert into public.tasks(organization_id,title,description,created_by_membership_id,origin) values('f3a10000-0000-0000-0000-000000000001','Safe title',repeat('D',4001),'f3a20000-0000-0000-0000-000000000001','manual')$$,
  '23514', null, 'oversized description is rejected');
select throws_ok($$insert into public.tasks(organization_id,title,description,created_by_membership_id,origin) values('f3a10000-0000-0000-0000-000000000001','Safe title',E'Unsafe\tDescription','f3a20000-0000-0000-0000-000000000001','manual')$$,
  '23514', null, 'description control characters are rejected');
select throws_ok($$insert into public.tasks(organization_id,title,description,created_by_membership_id,origin) values('f3a10000-0000-0000-0000-000000000001','Safe title','<Unsafe>','f3a20000-0000-0000-0000-000000000001','manual')$$,
  '23514', null, 'description HTML delimiters are rejected');

-- Lifecycle timestamp invariants.
select throws_ok($$insert into public.tasks(organization_id,title,status,created_by_membership_id,completed_at,origin) values('f3a10000-0000-0000-0000-000000000001','Open completed timestamp','open','f3a20000-0000-0000-0000-000000000001',now(),'manual')$$,
  '23514', null, 'open Task rejects completed timestamp');
select throws_ok($$insert into public.tasks(organization_id,title,status,created_by_membership_id,canceled_at,origin) values('f3a10000-0000-0000-0000-000000000001','Open canceled timestamp','open','f3a20000-0000-0000-0000-000000000001',now(),'manual')$$,
  '23514', null, 'open Task rejects canceled timestamp');
select throws_ok($$insert into public.tasks(organization_id,title,status,created_by_membership_id,completed_at,origin) values('f3a10000-0000-0000-0000-000000000001','Progress completed timestamp','in_progress','f3a20000-0000-0000-0000-000000000001',now(),'manual')$$,
  '23514', null, 'in-progress Task rejects completed timestamp');
select throws_ok($$insert into public.tasks(organization_id,title,status,created_by_membership_id,canceled_at,origin) values('f3a10000-0000-0000-0000-000000000001','Progress canceled timestamp','in_progress','f3a20000-0000-0000-0000-000000000001',now(),'manual')$$,
  '23514', null, 'in-progress Task rejects canceled timestamp');
select throws_ok($$insert into public.tasks(organization_id,title,status,created_by_membership_id,origin) values('f3a10000-0000-0000-0000-000000000001','Completed missing timestamp','completed','f3a20000-0000-0000-0000-000000000001','manual')$$,
  '23514', null, 'completed Task requires completed timestamp');
select throws_ok($$insert into public.tasks(organization_id,title,status,created_by_membership_id,completed_at,canceled_at,origin) values('f3a10000-0000-0000-0000-000000000001','Completed with cancel','completed','f3a20000-0000-0000-0000-000000000001',now(),now(),'manual')$$,
  '23514', null, 'completed Task rejects canceled timestamp');
select throws_ok($$insert into public.tasks(organization_id,title,status,created_by_membership_id,origin) values('f3a10000-0000-0000-0000-000000000001','Canceled missing timestamp','canceled','f3a20000-0000-0000-0000-000000000001','manual')$$,
  '23514', null, 'canceled Task requires canceled timestamp');
select throws_ok($$insert into public.tasks(organization_id,title,status,created_by_membership_id,completed_at,canceled_at,origin) values('f3a10000-0000-0000-0000-000000000001','Canceled with completion','canceled','f3a20000-0000-0000-0000-000000000001',now(),now(),'manual')$$,
  '23514', null, 'canceled Task rejects completed timestamp and both timestamps');

-- Controlled related-entity pair without a pretend polymorphic FK.
select lives_ok($$insert into public.tasks(organization_id,title,created_by_membership_id,origin) values('f3a10000-0000-0000-0000-000000000001','No relation','f3a20000-0000-0000-0000-000000000001','manual')$$,
  'both related-entity values may be NULL');
select lives_ok($$
  insert into public.tasks(
    organization_id, title, created_by_membership_id, origin,
    related_entity_type, related_entity_id
  )
  select
    'f3a10000-0000-0000-0000-000000000001',
    'Related ' || relation_type,
    'f3a20000-0000-0000-0000-000000000001',
    'manual', relation_type, pg_catalog.gen_random_uuid()
  from unnest(array[
    'campaign', 'advertiser', 'opportunity', 'placement',
    'artwork_package', 'payment_receipt', 'production_package',
    'printer_submission'
  ]) as relation_type
$$, 'every current related-entity type is accepted as a complete pair');
select throws_ok($$insert into public.tasks(organization_id,title,created_by_membership_id,origin,related_entity_type) values('f3a10000-0000-0000-0000-000000000001','Type only','f3a20000-0000-0000-0000-000000000001','manual','campaign')$$,
  '23514', null, 'related-entity type without ID is rejected');
select throws_ok($$insert into public.tasks(organization_id,title,created_by_membership_id,origin,related_entity_id) values('f3a10000-0000-0000-0000-000000000001','ID only','f3a20000-0000-0000-0000-000000000001','manual',gen_random_uuid())$$,
  '23514', null, 'related-entity ID without type is rejected');
select throws_ok($$insert into public.tasks(organization_id,title,created_by_membership_id,origin,related_entity_type,related_entity_id) values('f3a10000-0000-0000-0000-000000000001','Unknown relation','f3a20000-0000-0000-0000-000000000001','manual','website',gen_random_uuid())$$,
  '23514', null, 'unknown related-entity type is rejected');

-- Attention linkage is strict informational lineage only.
select throws_ok($$insert into public.tasks(organization_id,title,created_by_membership_id,origin) values('f3a10000-0000-0000-0000-000000000001','Missing attention key','f3a20000-0000-0000-0000-000000000001','from_attention')$$,
  '23514', null, 'attention origin requires source key');
select throws_ok($$insert into public.tasks(organization_id,title,created_by_membership_id,origin,source_attention_key) values('f3a10000-0000-0000-0000-000000000001','Malformed attention key','f3a20000-0000-0000-0000-000000000001','from_attention','oa1_short')$$,
  '23514', null, 'malformed attention key is rejected');
select throws_ok($$insert into public.tasks(organization_id,title,created_by_membership_id,origin,source_attention_key) values('f3a10000-0000-0000-0000-000000000001','Uppercase attention key','f3a20000-0000-0000-0000-000000000001','from_attention','oa1_AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA')$$,
  '23514', null, 'attention key requires lowercase hex');
select throws_ok($$insert into public.tasks(organization_id,title,created_by_membership_id,origin,source_attention_key) values('f3a10000-0000-0000-0000-000000000001','Manual key','f3a20000-0000-0000-0000-000000000001','manual','oa1_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa')$$,
  '23514', null, 'manual origin rejects attention key');
select throws_ok($$insert into public.tasks(organization_id,title,created_by_membership_id,origin,source_attention_key) values('f3a10000-0000-0000-0000-000000000001','Automation key','f3a20000-0000-0000-0000-000000000001','automation_handoff','oa1_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa')$$,
  '23514', null, 'automation handoff rejects attention key');
select lives_ok($$
  insert into public.tasks(
    organization_id, title, created_by_membership_id,
    origin, source_attention_key
  ) values
    ('f3a10000-0000-0000-0000-000000000001','Recurring attention A','f3a20000-0000-0000-0000-000000000001','from_attention','oa1_bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb')
$$, 'one active Task is accepted for an attention key');
select throws_ok($$
  insert into public.tasks(
    organization_id, title, created_by_membership_id,
    origin, source_attention_key
  ) values
    ('f3a10000-0000-0000-0000-000000000001','Recurring attention B','f3a20000-0000-0000-0000-000000000001','from_attention','oa1_bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb')
$$, '23505', null,
  'F3B rejects a second active Task from the same attention key');
select lives_ok($$
  update public.tasks
  set status = 'completed', completed_at = pg_catalog.transaction_timestamp()
  where title = 'Recurring attention A';
  insert into public.tasks(
    organization_id, title, created_by_membership_id,
    origin, source_attention_key
  ) values
    ('f3a10000-0000-0000-0000-000000000001','Recurring attention later','f3a20000-0000-0000-0000-000000000001','from_attention','oa1_bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb');
$$, 'terminal history does not block a later active Task');

-- Membership tenant lineage and status independence.
select lives_ok($$insert into public.tasks(organization_id,title,assignee_membership_id,created_by_membership_id,origin) values('f3a10000-0000-0000-0000-000000000001','Same tenant Memberships','f3a20000-0000-0000-0000-000000000001','f3a20000-0000-0000-0000-000000000001','manual')$$,
  'same-organization creator and assignee are accepted');
select throws_ok($$insert into public.tasks(organization_id,title,created_by_membership_id,origin) values('f3a10000-0000-0000-0000-000000000001','Foreign creator','f3a20000-0000-0000-0000-000000000002','manual')$$,
  '23503', null, 'cross-organization creator is rejected');
select throws_ok($$insert into public.tasks(organization_id,title,assignee_membership_id,created_by_membership_id,origin) values('f3a10000-0000-0000-0000-000000000001','Foreign assignee','f3a20000-0000-0000-0000-000000000002','f3a20000-0000-0000-0000-000000000001','manual')$$,
  '23503', null, 'cross-organization assignee is rejected');
select lives_ok($$insert into public.tasks(id,organization_id,title,assignee_membership_id,created_by_membership_id,origin) values('f3a30000-0000-0000-0000-000000000010','f3a10000-0000-0000-0000-000000000001','Inactive historical lineage','f3a20000-0000-0000-0000-000000000003','f3a20000-0000-0000-0000-000000000003','manual')$$,
  'inactive same-organization Membership remains valid historical lineage');
select lives_ok($$update public.organization_memberships set status='archived' where id='f3a20000-0000-0000-0000-000000000001'$$,
  'a referenced Membership may become inactive without invalidating Tasks');
select ok(exists(select 1 from public.tasks where id='f3a30000-0000-0000-0000-000000000001'),
  'Task remains after creator Membership becomes inactive');

-- Task event taxonomy, tenant lineage, JSON shape, and immutability.
select lives_ok($$
  insert into public.task_events(
    organization_id, task_id, actor_membership_id,
    event_type, previous_values, new_values
  )
  select
    'f3a10000-0000-0000-0000-000000000001',
    'f3a30000-0000-0000-0000-000000000001',
    'f3a20000-0000-0000-0000-000000000001',
    event_type, '{}'::jsonb, '{}'::jsonb
  from unnest(array[
    'created', 'started', 'returned_to_open', 'completed', 'canceled',
    'reassigned', 'due_date_changed', 'priority_changed',
    'details_updated', 'relation_changed'
  ]) as event_type
$$, 'exact compact Task event taxonomy is accepted');
select throws_ok($$insert into public.task_events(organization_id,task_id,actor_membership_id,event_type) values('f3a10000-0000-0000-0000-000000000001','f3a30000-0000-0000-0000-000000000001','f3a20000-0000-0000-0000-000000000001','commented')$$,
  '23514', null, 'unknown Task event type is rejected');
select throws_ok($$insert into public.task_events(organization_id,task_id,actor_membership_id,event_type,previous_values) values('f3a10000-0000-0000-0000-000000000001','f3a30000-0000-0000-0000-000000000001','f3a20000-0000-0000-0000-000000000001','created','[]')$$,
  '23514', null, 'Task event previous values must be an object when present');
select throws_ok($$insert into public.task_events(organization_id,task_id,actor_membership_id,event_type,new_values) values('f3a10000-0000-0000-0000-000000000001','f3a30000-0000-0000-0000-000000000001','f3a20000-0000-0000-0000-000000000001','created','[]')$$,
  '23514', null, 'Task event new values must be an object when present');
select lives_ok($$insert into public.tasks(id,organization_id,title,created_by_membership_id,origin) values('f3a30000-0000-0000-0000-000000000011','f3a10000-0000-0000-0000-000000000002','Foreign Task','f3a20000-0000-0000-0000-000000000002','manual')$$,
  'foreign Task fixture is valid in its own organization');
select throws_ok($$insert into public.task_events(organization_id,task_id,actor_membership_id,event_type) values('f3a10000-0000-0000-0000-000000000001','f3a30000-0000-0000-0000-000000000011','f3a20000-0000-0000-0000-000000000001','created')$$,
  '23503', null, 'cross-organization Task event parent is rejected');
select throws_ok($$insert into public.task_events(organization_id,task_id,actor_membership_id,event_type) values('f3a10000-0000-0000-0000-000000000001','f3a30000-0000-0000-0000-000000000001','f3a20000-0000-0000-0000-000000000002','created')$$,
  '23503', null, 'cross-organization Task event actor is rejected');
select lives_ok($$insert into public.task_events(organization_id,task_id,actor_membership_id,event_type) values('f3a10000-0000-0000-0000-000000000001','f3a30000-0000-0000-0000-000000000010','f3a20000-0000-0000-0000-000000000003','created')$$,
  'inactive actor Membership remains valid historical event lineage');
select throws_ok($$update public.task_events set event_type='started' where task_id='f3a30000-0000-0000-0000-000000000001'$$,
  '55000', 'TASK_EVENT_IMMUTABLE', 'Task event UPDATE fails exact immutable token');
select throws_ok($$delete from public.task_events where task_id='f3a30000-0000-0000-0000-000000000001'$$,
  '55000', 'TASK_EVENT_IMMUTABLE', 'Task event DELETE fails exact immutable token');

-- Task state remains mutable only for privileged administration now and future
-- controlled workflows later; updated_at never relies on application code.
select lives_ok($$update public.tasks set priority='high', updated_at='2000-01-01' where id='f3a30000-0000-0000-0000-000000000001'$$,
  'Task table has no blanket immutability guard');
select is((select updated_at from public.tasks where id='f3a30000-0000-0000-0000-000000000001'),
  pg_catalog.transaction_timestamp(), 'Task updated_at is database maintained');

select * from finish();
rollback;

-- Phase F3A establishes durable Human Tasks and their immutable domain event
-- history. Application reads and writes remain closed until controlled F3B
-- SECURITY DEFINER workflows are introduced.

create table public.tasks (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  title text not null,
  description text,
  status text not null default 'open',
  priority text not null default 'normal',
  assignee_membership_id uuid,
  created_by_membership_id uuid not null,
  due_at timestamptz,
  completed_at timestamptz,
  canceled_at timestamptz,
  related_entity_type text,
  related_entity_id uuid,
  origin text not null,
  source_attention_key text,
  created_at timestamptz not null
    default pg_catalog.transaction_timestamp(),
  updated_at timestamptz not null
    default pg_catalog.transaction_timestamp(),
  constraint tasks_organization_fk
    foreign key (organization_id)
    references public.organizations(id),
  constraint tasks_creator_membership_fk
    foreign key (organization_id, created_by_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint tasks_assignee_membership_fk
    foreign key (organization_id, assignee_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint tasks_organization_id_key
    unique (organization_id, id),
  constraint tasks_title_check
    check (
      title = pg_catalog.btrim(pg_catalog.normalize(title, 'NFKC'))
      and pg_catalog.char_length(title) between 1 and 200
      and title !~ '[<>[:cntrl:]]'
    ),
  constraint tasks_description_check
    check (
      description is null
      or (
        description = pg_catalog.btrim(
          pg_catalog.normalize(description, 'NFKC')
        )
        and pg_catalog.char_length(description) between 1 and 4000
        and description !~ '[<>[:cntrl:]]'
      )
    ),
  constraint tasks_status_check
    check (status in ('open', 'in_progress', 'completed', 'canceled')),
  constraint tasks_priority_check
    check (priority in ('normal', 'high', 'urgent')),
  constraint tasks_origin_check
    check (origin in ('manual', 'from_attention', 'automation_handoff')),
  constraint tasks_lifecycle_timestamps_check
    check (
      (
        status in ('open', 'in_progress')
        and completed_at is null
        and canceled_at is null
      )
      or (
        status = 'completed'
        and completed_at is not null
        and canceled_at is null
      )
      or (
        status = 'canceled'
        and canceled_at is not null
        and completed_at is null
      )
    ),
  constraint tasks_related_entity_pair_check
    check (
      (related_entity_type is null and related_entity_id is null)
      or (
        related_entity_type is not null
        and related_entity_type in (
          'campaign',
          'advertiser',
          'opportunity',
          'placement',
          'artwork_package',
          'payment_receipt',
          'production_package',
          'printer_submission'
        )
        and related_entity_id is not null
      )
    ),
  constraint tasks_attention_lineage_check
    check (
      (
        origin = 'from_attention'
        and source_attention_key is not null
        and source_attention_key ~ '^oa1_[0-9a-f]{64}$'
      )
      or (
        origin <> 'from_attention'
        and source_attention_key is null
      )
    )
);

create table public.task_events (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  organization_id uuid not null,
  task_id uuid not null,
  actor_membership_id uuid not null,
  event_type text not null,
  previous_values jsonb,
  new_values jsonb,
  created_at timestamptz not null
    default pg_catalog.transaction_timestamp(),
  constraint task_events_organization_fk
    foreign key (organization_id)
    references public.organizations(id),
  constraint task_events_task_fk
    foreign key (organization_id, task_id)
    references public.tasks(organization_id, id),
  constraint task_events_actor_membership_fk
    foreign key (organization_id, actor_membership_id)
    references public.organization_memberships(organization_id, id),
  constraint task_events_event_type_check
    check (
      event_type in (
        'created',
        'started',
        'returned_to_open',
        'completed',
        'canceled',
        'reassigned',
        'due_date_changed',
        'priority_changed',
        'details_updated',
        'relation_changed'
      )
    ),
  constraint task_events_previous_values_check
    check (
      previous_values is null
      or pg_catalog.jsonb_typeof(previous_values) = 'object'
    ),
  constraint task_events_new_values_check
    check (
      new_values is null
      or pg_catalog.jsonb_typeof(new_values) = 'object'
    )
);

-- Active organization queue ordered by status and due time. NULL due dates
-- naturally remain queryable without persisting any overdue derivative.
create index tasks_organization_active_due_idx
  on public.tasks(organization_id, status, due_at)
  where status in ('open', 'in_progress');

-- Personal queue plus full tenant-safe assignee-FK maintenance. This remains a
-- full index because terminal Tasks retain historical assignee lineage.
create index tasks_organization_assignee_status_due_idx
  on public.tasks(
    organization_id,
    assignee_membership_id,
    status,
    due_at
  );

-- Historical organization Task listing.
create index tasks_organization_created_at_idx
  on public.tasks(organization_id, created_at);

-- Tenant-safe creator-membership FK maintenance and creator history lookup.
create index tasks_organization_creator_idx
  on public.tasks(organization_id, created_by_membership_id);

-- Subject history and future entity-detail Task lookup. Only related Tasks
-- occupy this index; the relation remains controlled text plus UUID, not a
-- pretend polymorphic foreign key.
create index tasks_organization_related_entity_idx
  on public.tasks(
    organization_id,
    related_entity_type,
    related_entity_id
  )
  where related_entity_type is not null;

-- Authoritative chronological history for one tenant-scoped Task; also
-- supports composite task-FK maintenance.
create index task_events_organization_task_created_at_idx
  on public.task_events(organization_id, task_id, created_at);

-- Tenant-safe actor-membership FK maintenance and future actor history lookup.
create index task_events_organization_actor_idx
  on public.task_events(organization_id, actor_membership_id);

comment on table public.tasks is
  'Internal durable Human Task state; distinct from ephemeral operational attention and writable only through future controlled workflows.';
comment on column public.tasks.source_attention_key is
  'Informational immutable-origin lineage to one derived oa1 attention key; never a foreign key or dynamic dependency.';
comment on column public.tasks.related_entity_type is
  'Controlled Atlas domain concept paired with related_entity_id; future RPCs validate the referenced tenant entity without pretending a polymorphic FK exists.';
comment on table public.task_events is
  'Internal append-only authoritative Human Task lifecycle and change evidence.';

comment on index public.tasks_pkey is
  'Primary-key identity and exact Task lookup.';
comment on index public.tasks_organization_id_key is
  'Provides the tenant-safe parent identity required by Task event evidence.';
comment on index public.tasks_organization_active_due_idx is
  'Serves active organization status and due-date queues.';
comment on index public.tasks_organization_assignee_status_due_idx is
  'Serves personal assignee queues and assignee-membership FK maintenance.';
comment on index public.tasks_organization_created_at_idx is
  'Serves organization Task history ordered by creation time.';
comment on index public.tasks_organization_creator_idx is
  'Supports creator-membership FK maintenance and creator history lookup.';
comment on index public.tasks_organization_related_entity_idx is
  'Serves tenant-safe related-entity Task lookup without a polymorphic FK.';
comment on index public.task_events_pkey is
  'Primary-key identity and exact Task event lookup.';
comment on index public.task_events_organization_task_created_at_idx is
  'Serves chronological Task history and task-FK maintenance.';
comment on index public.task_events_organization_actor_idx is
  'Supports actor-membership FK maintenance and actor history lookup.';

create function public.reject_task_event_mutation()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  raise exception using
    errcode = '55000',
    message = 'TASK_EVENT_IMMUTABLE';
end
$$;

alter function public.reject_task_event_mutation() owner to postgres;
revoke all on function public.reject_task_event_mutation()
  from public, anon, authenticated, service_role;

create trigger task_events_reject_mutation
before update or delete on public.task_events
for each row
execute function public.reject_task_event_mutation();

-- Atlas's existing timestamp trigger supplies authoritative transaction time
-- for every future controlled Task update.
create trigger tasks_set_updated_at
before update on public.tasks
for each row
execute function public.set_updated_at();

alter table public.tasks owner to postgres;
alter table public.task_events owner to postgres;
alter table public.tasks enable row level security;
alter table public.task_events enable row level security;

-- F3A intentionally creates no policies and no application table authority.
-- Future read/mutation RPCs will be the sole application-semantic boundary.
revoke all on public.tasks, public.task_events
  from public, anon, authenticated, service_role;

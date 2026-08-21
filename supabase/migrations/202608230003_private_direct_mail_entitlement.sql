create table public.organization_direct_mail_entitlements (
  organization_id uuid primary key
    references public.organizations(id) on delete cascade,
  enabled boolean not null default false,
  provisioned_at timestamptz not null default pg_catalog.now(),
  updated_at timestamptz not null default pg_catalog.now()
);

comment on table public.organization_direct_mail_entitlements is
  'Private platform-provisioned Organization authority for Direct Mail. Application roles receive only a selected-Organization boolean projection.';

revoke all on table public.organization_direct_mail_entitlements
from public, anon, authenticated, service_role;

insert into public.organization_direct_mail_entitlements(organization_id, enabled)
select organization.id, true
from public.organizations as organization
where exists (
  select 1 from public.campaigns as campaign
  where campaign.organization_id=organization.id
)
or exists (
  select 1 from public.placements as placement
  where placement.organization_id=organization.id
)
or exists (
  select 1 from public.artwork_packages as artwork
  where artwork.organization_id=organization.id
)
or exists (
  select 1 from public.payment_receipts as receipt
  where receipt.organization_id=organization.id
)
on conflict(organization_id) do update
set enabled=true, updated_at=pg_catalog.now();

create function public.has_selected_direct_mail_access(p_org_id uuid)
returns boolean
language sql
stable
security definer
set search_path=''
as $function$
  select auth.uid() is not null
    and exists (
      select 1
      from public.profiles as profile
      join public.organization_memberships as membership
        on membership.user_id=profile.id
        and membership.organization_id=profile.active_organization_id
        and membership.status='active'
        and membership.role in (
          'owner','administrator','sales_manager','salesperson','designer','finance'
        )
      join public.organizations as organization
        on organization.id=membership.organization_id
        and organization.status='active'
      where profile.id=auth.uid()
        and profile.status='active'
        and profile.active_organization_id=p_org_id
        and (
          exists (
            select 1
            from public.organization_direct_mail_entitlements as entitlement
            where entitlement.organization_id=organization.id
              and entitlement.enabled
          )
          or (
            not exists (
              select 1
              from public.organization_direct_mail_entitlements as entitlement
              where entitlement.organization_id=organization.id
            )
            and exists (
              select 1 from public.campaigns as campaign
              where campaign.organization_id=organization.id
            )
          )
        )
    );
$function$;

alter function public.has_selected_direct_mail_access(uuid) owner to postgres;
revoke all on function public.has_selected_direct_mail_access(uuid)
from public, anon, authenticated, service_role;
grant execute on function public.has_selected_direct_mail_access(uuid)
to authenticated;

create function public.require_selected_direct_mail_access(p_org_id uuid)
returns void
language plpgsql
stable
security definer
set search_path=''
as $function$
begin
  if auth.uid() is null then
    raise exception using errcode='28000', message='AUTH_REQUIRED';
  end if;
  if p_org_id is null or not exists (
    select 1
    from public.profiles as profile
    join public.organization_memberships as membership
      on membership.user_id=profile.id
      and membership.organization_id=profile.active_organization_id
      and membership.status='active'
    join public.organizations as organization
      on organization.id=membership.organization_id
      and organization.status='active'
    where profile.id=auth.uid()
      and profile.status='active'
      and profile.active_organization_id=p_org_id
  ) then
    return;
  end if;
  if exists (
    select 1
    from public.profiles as profile
    join public.organization_memberships as membership
      on membership.user_id=profile.id
      and membership.organization_id=profile.active_organization_id
      and membership.status='active'
    where profile.id=auth.uid()
      and profile.status='active'
      and profile.active_organization_id=p_org_id
      and membership.role='advertiser'
  ) then
    return;
  end if;
  if not public.has_selected_direct_mail_access(p_org_id) then
    raise exception using errcode='42501', message='NOT_AUTHORIZED';
  end if;
end
$function$;

alter function public.require_selected_direct_mail_access(uuid) owner to postgres;
revoke all on function public.require_selected_direct_mail_access(uuid)
from public, anon, authenticated, service_role;

create function public.require_selected_direct_mail_read_access(p_org_id uuid)
returns void
language plpgsql
stable
security definer
set search_path=''
as $function$
begin
  if auth.uid() is null then
    raise exception using errcode='28000', message='AUTH_REQUIRED';
  end if;
  if p_org_id is null or not exists (
    select 1
    from public.profiles as profile
    join public.organization_memberships as membership
      on membership.user_id=profile.id
      and membership.organization_id=profile.active_organization_id
      and membership.status='active'
    join public.organizations as organization
      on organization.id=membership.organization_id
      and organization.status='active'
    where profile.id=auth.uid()
      and profile.status='active'
      and profile.active_organization_id=p_org_id
  ) then
    return;
  end if;
  if public.has_selected_direct_mail_access(p_org_id) then
    return;
  end if;
  if not exists (
    select 1 from public.organization_direct_mail_entitlements as entitlement
    where entitlement.organization_id=p_org_id
  ) and not exists (
    select 1 from public.campaigns as campaign
    where campaign.organization_id=p_org_id
  ) then
    return;
  end if;
  raise exception using errcode='42501', message='NOT_AUTHORIZED';
end
$function$;

alter function public.require_selected_direct_mail_read_access(uuid) owner to postgres;
revoke all on function public.require_selected_direct_mail_read_access(uuid)
from public, anon, authenticated, service_role;

drop function public.get_selected_organization_module_access(uuid);
create function public.get_selected_organization_module_access(p_org_id uuid)
returns table(client_operations_enabled boolean, direct_mail_enabled boolean)
language plpgsql
stable
security definer
set search_path=''
as $function$
begin
  perform public.resolve_task_reader_context(p_org_id);

  return query
  select
    coalesce(client_operations.enabled, false),
    public.has_selected_direct_mail_access(p_org_id)
  from public.organizations as organization
  left join public.organization_client_operations_entitlements as client_operations
    on client_operations.organization_id=organization.id
  where organization.id=p_org_id
    and organization.status='active';
end
$function$;

alter function public.get_selected_organization_module_access(uuid) owner to postgres;
revoke all on function public.get_selected_organization_module_access(uuid)
from public, anon, authenticated, service_role;
grant execute on function public.get_selected_organization_module_access(uuid)
to authenticated;

do $guards$
declare
  function_record record;
  function_definition text;
  guarded_source text;
begin
  for function_record in
    select procedure.oid,
      procedure.proname,
      procedure.prosrc,
      procedure.proargnames[1] as organization_argument
    from pg_catalog.pg_proc as procedure
    join pg_catalog.pg_namespace as namespace on namespace.oid=procedure.pronamespace
    join pg_catalog.pg_language as language on language.oid=procedure.prolang
    where namespace.nspname='public'
      and procedure.prokind='f'
      and procedure.prosecdef
      and language.lanname='plpgsql'
      and exists (
        select 1
        from pg_catalog.aclexplode(coalesce(
          procedure.proacl,
          pg_catalog.acldefault('f', procedure.proowner)
        )) as privilege
        join pg_catalog.pg_roles as grantee on grantee.oid=privilege.grantee
        where grantee.rolname='authenticated'
          and privilege.privilege_type='EXECUTE'
      )
      and (
        procedure.proname ~ '(advertiser|campaign|placement|artwork|payment|renewal|production)'
      )
      and procedure.proname !~ 'client'
  loop
    if function_record.organization_argument not in ('p_org_id', 'org_id') then
      raise exception 'Direct Mail guard cannot resolve Organization argument for %',
        function_record.proname;
    end if;

    guarded_source := pg_catalog.regexp_replace(
      function_record.prosrc,
      '\mbegin\M',
      pg_catalog.format(
        E'begin\n  perform public.require_selected_direct_mail_access(%I);',
        function_record.organization_argument
      )
    );
    if guarded_source=function_record.prosrc then
      raise exception 'Direct Mail guard cannot instrument %', function_record.proname;
    end if;

    function_definition := pg_catalog.replace(
      pg_catalog.pg_get_functiondef(function_record.oid),
      function_record.prosrc,
      guarded_source
    );
    execute function_definition;
  end loop;
end
$guards$;

do $mixed_read_guards$
declare
  function_record record;
  function_definition text;
  guarded_source text;
begin
  for function_record in
    select procedure.oid, procedure.proname, procedure.prosrc
    from pg_catalog.pg_proc as procedure
    join pg_catalog.pg_namespace as namespace on namespace.oid=procedure.pronamespace
    where namespace.nspname='public'
      and procedure.prosecdef
      and procedure.proname in (
        'get_operational_attention','get_operational_summary',
        'get_command_center_operational_attention'
      )
      and exists (
        select 1
        from pg_catalog.aclexplode(coalesce(
          procedure.proacl,
          pg_catalog.acldefault('f', procedure.proowner)
        )) as privilege
        join pg_catalog.pg_roles as grantee on grantee.oid=privilege.grantee
        where grantee.rolname='authenticated'
          and privilege.privilege_type='EXECUTE'
      )
  loop
    guarded_source := pg_catalog.regexp_replace(
      function_record.prosrc,
      '\mbegin\M',
      E'begin\n  perform public.require_selected_direct_mail_read_access(p_org_id);'
    );
    function_definition := pg_catalog.replace(
      pg_catalog.pg_get_functiondef(function_record.oid),
      function_record.prosrc,
      guarded_source
    );
    execute function_definition;
  end loop;
end
$mixed_read_guards$;

do $sql_guards$
declare
  function_record record;
  function_definition text;
  guarded_source text;
begin
  for function_record in
    select procedure.oid, procedure.proname, procedure.prosrc,
      procedure.proargnames[1] as organization_argument
    from pg_catalog.pg_proc as procedure
    join pg_catalog.pg_namespace as namespace on namespace.oid=procedure.pronamespace
    join pg_catalog.pg_language as language on language.oid=procedure.prolang
    where namespace.nspname='public'
      and procedure.prosecdef
      and language.lanname='sql'
      and exists (
        select 1
        from pg_catalog.aclexplode(coalesce(
          procedure.proacl,
          pg_catalog.acldefault('f', procedure.proowner)
        )) as privilege
        join pg_catalog.pg_roles as grantee on grantee.oid=privilege.grantee
        where grantee.rolname='authenticated'
          and privilege.privilege_type='EXECUTE'
      )
      and procedure.proname='reserve_campaign_slot'
  loop
    guarded_source := pg_catalog.format(
      E'\n  select public.require_selected_direct_mail_access(%I);\n%s',
      function_record.organization_argument,
      function_record.prosrc
    );
    function_definition := pg_catalog.replace(
      pg_catalog.pg_get_functiondef(function_record.oid),
      function_record.prosrc,
      guarded_source
    );
    execute function_definition;
  end loop;
end
$sql_guards$;

do $artwork_read_guard$
declare
  function_oid oid :=
    'public.can_read_artwork_placement(uuid,uuid)'::pg_catalog.regprocedure;
  function_definition text;
  original_source text;
  read_expression text;
  guarded_source text;
begin
  select procedure.prosrc into strict original_source
  from pg_catalog.pg_proc as procedure
  where procedure.oid=function_oid;
  read_expression := pg_catalog.regexp_replace(
    original_source, '^\s*select\s+', '', 'i'
  );
  read_expression := pg_catalog.regexp_replace(read_expression, ';\s*$', '');
  guarded_source := pg_catalog.format(
    E'\n  select public.has_selected_direct_mail_access(p_org_id)\n    and (%s);\n',
    read_expression
  );
  function_definition := pg_catalog.replace(
    pg_catalog.pg_get_functiondef(function_oid),
    original_source,
    guarded_source
  );
  execute function_definition;
end
$artwork_read_guard$;

do $artwork_upload_guard$
declare
  function_oid oid :=
    'public.can_insert_reserved_artwork_asset(text,text)'::pg_catalog.regprocedure;
  function_definition text;
  original_source text;
  guarded_source text;
begin
  select procedure.prosrc into strict original_source
  from pg_catalog.pg_proc as procedure
  where procedure.oid=function_oid;

  guarded_source := pg_catalog.regexp_replace(
    original_source,
    'auth\.uid\(\) is not null',
    E'auth.uid() is not null\n    and exists (\n      select 1 from public.artwork_asset_intakes as guarded_intake\n      where guarded_intake.storage_bucket=p_bucket_id\n        and guarded_intake.storage_object_path=p_object_name\n        and public.has_selected_direct_mail_access(guarded_intake.organization_id)\n    )'
  );
  if guarded_source=original_source then
    raise exception 'Direct Mail upload guard cannot be instrumented';
  end if;
  function_definition := pg_catalog.replace(
    pg_catalog.pg_get_functiondef(function_oid),
    original_source,
    guarded_source
  );
  execute function_definition;
end
$artwork_upload_guard$;

drop policy campaigns_select_selected_internal on public.campaigns;
create policy campaigns_select_selected_internal
on public.campaigns
for select
to authenticated
using (
  public.is_selected_internal_org_member(organization_id)
  and public.has_selected_direct_mail_access(organization_id)
);

drop policy slots_select_selected_internal on public.campaign_slots;
create policy slots_select_selected_internal
on public.campaign_slots
for select
to authenticated
using (
  public.is_selected_internal_org_member(organization_id)
  and public.has_selected_direct_mail_access(organization_id)
);

create function public.is_direct_mail_task_relation(p_relation_type text)
returns boolean
language sql
immutable
set search_path=''
as $function$
  select coalesce(p_relation_type in (
    'campaign','advertiser','opportunity','placement','artwork_package',
    'payment_receipt','production_package','printer_submission'
  ), false);
$function$;

alter function public.is_direct_mail_task_relation(text) owner to postgres;
revoke all on function public.is_direct_mail_task_relation(text)
from public, anon, authenticated, service_role;

do $task_guards$
declare
  function_record record;
  function_definition text;
  guarded_source text;
  denial_statement text;
  relation_argument text;
begin
  for function_record in
    select procedure.oid, procedure.proname, procedure.prosrc
    from pg_catalog.pg_proc as procedure
    join pg_catalog.pg_namespace as namespace on namespace.oid=procedure.pronamespace
    where namespace.nspname='public'
      and procedure.prosecdef
      and procedure.proname in (
        'task_existing_access_permitted','task_relation_permitted',
        'task_read_relation_permitted','task_phase_g_assignee_permitted',
        'task_relation_options_phase_f','task_read_related_label',
        'task_history_relation_display'
      )
  loop
    denial_statement := case
      when function_record.proname='task_relation_options_phase_f' then 'return;'
      when function_record.proname in (
        'task_read_related_label','task_history_relation_display'
      ) then 'return null;'
      else 'return false;'
    end;
    relation_argument := case
      when function_record.proname in (
        'task_relation_options_phase_f','task_history_relation_display'
      ) then 'p_relation_type'
      else 'p_related_entity_type'
    end;
    guarded_source := pg_catalog.regexp_replace(
      function_record.prosrc,
      '\mbegin\M',
      pg_catalog.format(
        E'begin\n  if public.is_direct_mail_task_relation(%I)\n    and not public.has_selected_direct_mail_access(p_org_id) then\n    %s\n  end if;',
        relation_argument,
        denial_statement
      )
    );
    function_definition := pg_catalog.replace(
      pg_catalog.pg_get_functiondef(function_record.oid),
      function_record.prosrc,
      guarded_source
    );
    execute function_definition;
  end loop;
end
$task_guards$;

do $task_read_guard$
declare
  function_oid oid :=
    'public.task_read_relation_permitted(uuid,uuid,public.organization_role,text,uuid)'::pg_catalog.regprocedure;
  function_definition text;
  original_source text;
  relation_expression text;
  guarded_source text;
begin
  select procedure.prosrc into strict original_source
  from pg_catalog.pg_proc as procedure
  where procedure.oid=function_oid;
  relation_expression := pg_catalog.regexp_replace(
    original_source, '^\s*select\s+', '', 'i'
  );
  relation_expression := pg_catalog.regexp_replace(
    relation_expression, ';\s*$', ''
  );
  guarded_source := pg_catalog.format(
    E'\n  select (\n    not public.is_direct_mail_task_relation(p_related_entity_type)\n    or public.has_selected_direct_mail_access(p_org_id)\n  ) and (%s);\n',
    relation_expression
  );
  function_definition := pg_catalog.replace(
    pg_catalog.pg_get_functiondef(function_oid),
    original_source,
    guarded_source
  );
  execute function_definition;
end
$task_read_guard$;

do $task_row_guards$
declare
  function_record record;
  function_definition text;
  guarded_source text;
begin
  for function_record in
    select procedure.oid, procedure.prosrc
    from pg_catalog.pg_proc as procedure
    join pg_catalog.pg_namespace as namespace on namespace.oid=procedure.pronamespace
    where namespace.nspname='public'
      and procedure.prosecdef
      and procedure.prosrc like '%where task.organization_id = p_org_id%'
  loop
    guarded_source := pg_catalog.replace(
      function_record.prosrc,
      'where task.organization_id = p_org_id',
      E'where task.organization_id = p_org_id\n    and (\n      not public.is_direct_mail_task_relation(task.related_entity_type)\n      or public.has_selected_direct_mail_access(p_org_id)\n    )'
    );
    function_definition := pg_catalog.replace(
      pg_catalog.pg_get_functiondef(function_record.oid),
      function_record.prosrc,
      guarded_source
    );
    execute function_definition;
  end loop;
end
$task_row_guards$;

comment on function public.has_selected_direct_mail_access(uuid) is
  'Fail-closed selected-Organization Direct Mail authority. Explicit disabled state overrides compatibility evidence.';

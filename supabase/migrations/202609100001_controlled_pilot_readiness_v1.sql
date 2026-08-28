-- Controlled Pilot Readiness V1 derives platform setup state exclusively from
-- authoritative configuration and accepted operational evidence.

create function public.controlled_pilot_readiness_key(
  p_actor_user_id uuid, p_provisioning_id uuid, p_version_material text
)
returns text language sql immutable security definer set search_path = '' as $$
  select 'cpr1_' || pg_catalog.encode(extensions.digest(
    pg_catalog.convert_to(pg_catalog.jsonb_build_array(
      'atlas.controlled-pilot-readiness.v1', p_actor_user_id::text,
      p_provisioning_id::text, p_version_material
    )::text, 'UTF8'), 'sha256'
  ), 'hex')
$$;

alter function public.controlled_pilot_readiness_key(uuid, uuid, text) owner to postgres;
revoke all on function public.controlled_pilot_readiness_key(uuid, uuid, text)
from public, anon, authenticated, service_role;

create function public.get_controlled_pilot_readiness()
returns table(
  readiness_key text,
  organization_name text,
  local_pilot_state text,
  hosted_preview_state text,
  production_state text,
  facts jsonb
)
language plpgsql stable security definer set search_path = '' as $$
declare v_actor record;
begin
  select * into v_actor from public.resolve_managed_client_provisioner();

  return query
  with latest_provisioning as (
    select distinct on (provisioning.client_organization_id)
      provisioning.*
    from public.managed_client_provisionings provisioning
    where provisioning.provider_organization_id = v_actor.provider_organization_id
    order by provisioning.client_organization_id,
      provisioning.occurred_at desc, provisioning.id desc
  ), evaluated as (
    select
      provisioning.id as provisioning_id,
      organization.name as organization_name,
      organization.status = 'active' as organization_active,
      organization.timezone_confirmed and exists (
        select 1 from pg_catalog.pg_timezone_names zone
        where zone.name = organization.timezone
      ) as timezone_ready,
      provisioning.modules,
      relationship.status = 'active'
        and relationship.provider_organization_id = provisioning.provider_organization_id
        and relationship.client_organization_id = provisioning.client_organization_id
        and 'client_core' = any(relationship.scopes)
        and (not ('client_operations'::public.managed_client_module = any(provisioning.modules))
          or 'service_delivery' = any(relationship.scopes))
        and (not ('sales'::public.managed_client_module = any(provisioning.modules))
          or 'sales' = any(relationship.scopes))
        and (not ('client_requests'::public.managed_client_module = any(provisioning.modules))
          or 'client_requests' = any(relationship.scopes))
        and (not ('reporting'::public.managed_client_module = any(provisioning.modules))
          or relationship.scopes @> array[
            'reporting', 'client_core', 'service_delivery', 'client_requests'
          ]::public.managed_service_scope[])
        and not exists (
          select 1 from public.managed_service_relationships conflict
          where conflict.client_organization_id = provisioning.client_organization_id
            and conflict.status = 'active' and conflict.id <> relationship.id
        ) as relationship_ready,
      exists (
        select 1
        from public.managed_service_operator_assignments assignment
        join public.organization_memberships provider_membership
          on provider_membership.id = assignment.provider_membership_id
          and provider_membership.organization_id = assignment.provider_organization_id
          and provider_membership.user_id = assignment.operator_user_id
          and provider_membership.status = 'active'
        join public.organization_memberships execution_membership
          on execution_membership.id = assignment.execution_membership_id
          and execution_membership.organization_id = assignment.client_organization_id
          and execution_membership.user_id = assignment.operator_user_id
          and execution_membership.status = 'archived'
          and execution_membership.role = assignment.effective_role
        join public.profiles profile
          on profile.id = assignment.operator_user_id and profile.status = 'active'
        where assignment.relationship_id = relationship.id
          and assignment.status = 'active'
          and assignment.scopes <@ relationship.scopes
          and 'client_core' = any(assignment.scopes)
          and (not ('client_operations'::public.managed_client_module = any(provisioning.modules))
            or 'service_delivery' = any(assignment.scopes))
          and (not ('sales'::public.managed_client_module = any(provisioning.modules))
            or 'sales' = any(assignment.scopes))
          and (not ('client_requests'::public.managed_client_module = any(provisioning.modules))
            or 'client_requests' = any(assignment.scopes))
          and (not ('reporting'::public.managed_client_module = any(provisioning.modules))
            or assignment.scopes @> array[
              'reporting', 'client_core', 'service_delivery', 'client_requests'
            ]::public.managed_service_scope[])
          and public.managed_service_role_permitted(
            provider_membership.role, assignment.effective_role
          )
      ) as operator_ready,
      exists (
        select 1 from public.client_access_invitations invitation
        where invitation.provisioning_id = provisioning.id
          and invitation.invited_role = 'owner'
      ) as owner_invitation_issued,
      exists (
        select 1
        from public.client_access_invitations invitation
        join public.organization_memberships membership
          on membership.organization_id = invitation.organization_id
          and membership.user_id = invitation.accepted_by_user_id
          and membership.role = 'owner' and membership.status = 'active'
        join public.profiles profile
          on profile.id = membership.user_id and profile.status = 'active'
        where invitation.provisioning_id = provisioning.id
          and invitation.invited_role = 'owner'
          and invitation.status = 'accepted'
      ) as owner_access_ready,
      exists (
        select 1
        from public.organization_client_operations_entitlements entitlement
        where entitlement.organization_id = organization.id and entitlement.enabled
      ) and exists (
        select 1
        from public.client_services client_service
        join public.service_definitions definition
          on definition.organization_id = client_service.organization_id
          and definition.id = client_service.service_definition_id
          and definition.status = 'active'
        join public.service_delivery_playbook_applications application
          on application.organization_id = client_service.organization_id
          and application.client_service_id = client_service.id
        where client_service.organization_id = organization.id
          and client_service.status = 'active'
      ) as service_delivery_ready,
      exists (
        select 1
        from public.managed_service_operator_assignments assignment
        join public.organization_memberships provider_membership
          on provider_membership.id = assignment.provider_membership_id
          and provider_membership.organization_id = assignment.provider_organization_id
          and provider_membership.user_id = assignment.operator_user_id
          and provider_membership.status = 'active'
        join public.organization_memberships execution_membership
          on execution_membership.id = assignment.execution_membership_id
          and execution_membership.organization_id = assignment.client_organization_id
          and execution_membership.user_id = assignment.operator_user_id
          and execution_membership.status = 'archived'
          and execution_membership.role = assignment.effective_role
        join public.profiles profile
          on profile.id = assignment.operator_user_id and profile.status = 'active'
        where assignment.relationship_id = relationship.id
          and public.trusted_website_source_routing_eligible(
            assignment.id, relationship.id, relationship.provider_organization_id,
            relationship.client_organization_id
          )
      ) as sales_ready,
      exists (
        select 1
        from public.trusted_website_lead_sources source
        left join public.trusted_website_lead_source_health health
          on health.source_id = source.id
        where source.organization_id = organization.id
          and source.provider_organization_id = provisioning.provider_organization_id
          and source.managed_relationship_id = relationship.id
          and source.status = 'active'
          and public.trusted_website_source_routing_eligible(
            source.routing_assignment_id, source.managed_relationship_id,
            source.provider_organization_id, source.organization_id
          )
          and exists (
            select 1 from public.trusted_website_lead_intakes intake
            where intake.source_id = source.id
              and (health.last_safe_failure_at is null
                or intake.accepted_at >= health.last_safe_failure_at)
          )
      ) as trusted_intake_ready,
      exists (
        select 1
        from public.managed_service_operator_assignments assignment
        join public.organization_memberships provider_membership
          on provider_membership.id = assignment.provider_membership_id
          and provider_membership.organization_id = assignment.provider_organization_id
          and provider_membership.user_id = assignment.operator_user_id
          and provider_membership.status = 'active'
        join public.organization_memberships execution_membership
          on execution_membership.id = assignment.execution_membership_id
          and execution_membership.organization_id = assignment.client_organization_id
          and execution_membership.user_id = assignment.operator_user_id
          and execution_membership.status = 'archived'
          and execution_membership.role = assignment.effective_role
        join public.profiles profile
          on profile.id = assignment.operator_user_id and profile.status = 'active'
        where assignment.relationship_id = relationship.id
          and assignment.status = 'active'
          and assignment.effective_role in (
            'administrator', 'sales_manager', 'salesperson'
          )
          and assignment.scopes @> array[
            'reporting', 'client_core', 'service_delivery', 'client_requests'
          ]::public.managed_service_scope[]
          and assignment.scopes <@ relationship.scopes
          and relationship.scopes @> array[
            'reporting', 'client_core', 'service_delivery', 'client_requests'
          ]::public.managed_service_scope[]
          and public.managed_service_role_permitted(
            provider_membership.role, assignment.effective_role
          )
      ) and exists (
        select 1 from public.organization_client_operations_entitlements entitlement
        where entitlement.organization_id = organization.id and entitlement.enabled
      ) as reporting_ready
    from latest_provisioning provisioning
    join public.organizations organization
      on organization.id = provisioning.client_organization_id
    join public.managed_service_relationships relationship
      on relationship.id = provisioning.relationship_id
  ), projected as (
    select evaluated.*,
      pg_catalog.jsonb_build_array(
        pg_catalog.jsonb_build_object(
          'code','organization','label','Organization and timezone',
          'state',case when organization_active and timezone_ready then 'ready' else 'blocked' end,
          'detail',case when not organization_active then 'Managed Organization is inactive.' when not timezone_ready then 'Confirm a valid Organization timezone.' else 'Active with a confirmed IANA timezone.' end,
          'resolver','Platform operator','destination','/managed-clients'
        ),
        pg_catalog.jsonb_build_object(
          'code','modules','label','Provisioned modules',
          'state',case when 'atlas_core'::public.managed_client_module = any(modules) then 'ready' else 'blocked' end,
          'detail',case when 'atlas_core'::public.managed_client_module = any(modules) then 'Atlas Core is provisioned; optional requirements follow the selected modules.' else 'Atlas Core provisioning evidence is missing.' end,
          'resolver','Platform operator','destination','/managed-clients'
        ),
        pg_catalog.jsonb_build_object(
          'code','relationship','label','Managed relationship',
          'state',case when relationship_ready then 'ready' else 'blocked' end,
          'detail',case when relationship_ready then 'Active, scope-bounded, and conflict-free.' else 'Repair revoked, mismatched, or conflicting managed authority.' end,
          'resolver','Platform operator','destination','/managed-clients'
        ),
        pg_catalog.jsonb_build_object(
          'code','operator','label','Provider operator',
          'state',case when operator_ready then 'ready' else 'blocked' end,
          'detail',case when operator_ready then 'At least one eligible provider operator is assigned.' else 'Assign an eligible provider operator.' end,
          'resolver','Provider administrator','destination','/managed-clients'
        ),
        pg_catalog.jsonb_build_object(
          'code','owner_access','label','Initial Owner access',
          'state',case when owner_invitation_issued and owner_access_ready then 'ready' else 'blocked' end,
          'detail',case when not owner_invitation_issued then 'Issue the prepared Owner invitation.' when not owner_access_ready then 'Owner invitation is not accepted into active Client Home access.' else 'Owner invitation accepted with active Client Home access.' end,
          'resolver','Client owner','destination','/managed-clients'
        ),
        pg_catalog.jsonb_build_object(
          'code','service_delivery','label','Service delivery',
          'state',case when not ('client_operations'::public.managed_client_module = any(modules)) then 'not_required' when service_delivery_ready then 'ready' else 'blocked' end,
          'detail',case when not ('client_operations'::public.managed_client_module = any(modules)) then 'Not required by selected modules.' when service_delivery_ready then 'Client Operations is enabled with an active Service and applied Playbook.' else 'Enable Client Operations, activate a Service, and apply its Playbook.' end,
          'resolver','Provider administrator','destination','/managed-portfolio'
        ),
        pg_catalog.jsonb_build_object(
          'code','sales','label','Managed Sales',
          'state',case when not ('sales'::public.managed_client_module = any(modules)) then 'not_required' when sales_ready then 'ready' else 'blocked' end,
          'detail',case when not ('sales'::public.managed_client_module = any(modules)) then 'Not required by selected modules.' when sales_ready then 'Sales scope, eligible owner, and manual Lead intake are available.' else 'Restore Sales scope and an eligible routing owner.' end,
          'resolver','Provider administrator','destination','/managed-portfolio'
        ),
        pg_catalog.jsonb_build_object(
          'code','trusted_intake','label','Trusted Website intake',
          'state',case when not ('sales'::public.managed_client_module = any(modules)) then 'not_required' when trusted_intake_ready then 'ready' else 'blocked' end,
          'detail',case when not ('sales'::public.managed_client_module = any(modules)) then 'Not required by selected modules.' when trusted_intake_ready then 'Active source routing has a successful local signed submission after any recorded failure.' else 'Configure an active source and prove one current local signed submission.' end,
          'resolver','Platform operator','destination','/managed-clients'
        ),
        pg_catalog.jsonb_build_object(
          'code','reporting','label','Client Service Reporting',
          'state',case when not ('reporting'::public.managed_client_module = any(modules)) then 'not_required' when reporting_ready then 'ready' else 'blocked' end,
          'detail',case when not ('reporting'::public.managed_client_module = any(modules)) then 'Not required by selected modules.' when reporting_ready then 'Authoritative finalization capability is configured.' else 'Restore Reporting and dependent managed scopes with Client Operations enabled.' end,
          'resolver','Provider administrator','destination','/managed-portfolio'
        )
      ) as readiness_facts
    from evaluated
  )
  select
    public.controlled_pilot_readiness_key(
      v_actor.actor_user_id, projected.provisioning_id,
      projected.readiness_facts::text
    ),
    projected.organization_name,
    case when not exists (
      select 1 from pg_catalog.jsonb_array_elements(projected.readiness_facts) fact
      where fact->>'state' = 'blocked'
    ) then 'ready' else 'blocked' end,
    'not_established'::text,
    'configuration_incomplete'::text,
    projected.readiness_facts
  from projected
  order by pg_catalog.lower(projected.organization_name), projected.provisioning_id;
end
$$;

alter function public.get_controlled_pilot_readiness() owner to postgres;
revoke all on function public.get_controlled_pilot_readiness()
from public, anon, service_role;
grant execute on function public.get_controlled_pilot_readiness()
to authenticated;

comment on function public.get_controlled_pilot_readiness() is
  'Platform-authorized, evidence-derived readiness for provisioned managed Clients; hosted and production claims fail closed.';

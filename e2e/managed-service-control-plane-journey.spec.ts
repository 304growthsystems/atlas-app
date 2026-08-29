import { spawnSync } from "node:child_process";
import { generateKeyPairSync, sign } from "node:crypto";

import { expect, test, type BrowserContext, type Page } from "@playwright/test";
import { runHostedPreviewSql } from "../scripts/hosted-preview-browser-acceptance.mjs";

const PASSWORD = "AtlasManagedV1!2026";
const PROVIDER_OWNER = {
  id: "fd000000-0000-4000-8000-000000000001",
  email: "atlas-cp-fd00-provider-owner@atlas-local.test",
  name: "Morgan Provider Owner",
};
const ASSIGNED_OPERATOR = {
  id: "fd000000-0000-4000-8000-000000000002",
  email: "atlas-cp-fd00-field-operator@atlas-local.test",
  name: "Riley Field Operator",
};
const UNAUTHORIZED_OPERATOR = {
  id: "fd000000-0000-4000-8000-000000000003",
  email: "atlas-cp-fd00-unassigned-operator@atlas-local.test",
  name: "Casey Unassigned Operator",
};
const CLIENT_OWNER = {
  id: "fd000000-0000-4000-8000-000000000004",
  email: "atlas-cp-fd00-client-owner@atlas-local.test",
  name: "Avery Client Owner",
};
const PROVIDER = {
  id: "fd100000-0000-4000-8000-000000000001",
  name: "ATLAS-CP-FD00 Northstar Managed Services",
};
const MANAGED_CLIENT = {
  id: "fd200000-0000-4000-8000-000000000001",
  name: "ATLAS-CP-FD00 Juniper Family Dental",
  membershipId: "fd300000-0000-4000-8000-000000000004",
  clientId: "fd400000-0000-4000-8000-000000000001",
  clientName: "Juniper Care Group",
};
const UNRELATED_CLIENT = {
  id: "fd200000-0000-4000-8000-000000000002",
  name: "ATLAS-CP-FD00 Harborlight Veterinary",
  membershipId: "fd300000-0000-4000-8000-000000000005",
  clientId: "fd400000-0000-4000-8000-000000000002",
  clientName: "Harborlight Animal Care",
};
const PROVIDER_OWNER_MEMBERSHIP_ID = "fd300000-0000-4000-8000-000000000001";
const ASSIGNED_OPERATOR_MEMBERSHIP_ID = "fd300000-0000-4000-8000-000000000002";
const UNAUTHORIZED_OPERATOR_MEMBERSHIP_ID = "fd300000-0000-4000-8000-000000000003";
const SERVICE_DEFINITION_ID = "fd500000-0000-4000-8000-000000000001";
const SERVICE_NAME = "Continuity Operations Review";
const CLIENT_SERVICE_ID = "fd510000-0000-4000-8000-000000000001";
const SERVICE_OBLIGATION_ID = "fd520000-0000-4000-8000-000000000001";
const SERVICE_OCCURRENCE_ID = "fd530000-0000-4000-8000-000000000001";
const HANDOFF_PLAYBOOK_ID = "fd540000-0000-4000-8000-000000000001";
const HANDOFF_PLAYBOOK_VERSION_ID = "fd550000-0000-4000-8000-000000000001";
const HANDOFF_TEMPLATE_ID = "fd560000-0000-4000-8000-000000000001";
const SOLD_SERVICES_DECISION_OPERATION_ID = "fd570000-0000-4000-8000-000000000001";
const SERVICE_HANDOFF_OPERATION_ID = "fd580000-0000-4000-8000-000000000001";
const NO_ONBOARDING_DECISION_OPERATION_ID = "fd590000-0000-4000-8000-000000000001";
const PROVISION_OPERATION_ID = "fd600000-0000-4000-8000-000000000001";
const PLATFORM_PROVISIONER_ID = "fd610000-0000-4000-8000-000000000001";
const FORGED_CLIENT_ID = "fd400000-0000-4000-8000-000000000099";
const REPORT_SUMMARY = "304 reviewed the scheduled continuity work and confirmed the current follow-up.";
const REPORT_PRIORITIES = "Complete the open continuity review and confirm the next service date.";
const SALES_REPORT_SUMMARY = "304 completed the first sales follow-up and activated the confirmed service.";
const SALES_REPORT_PRIORITIES = "Continue the newly active service and monitor the next delivery obligation.";
const LEAD_BUSINESS_NAME = "Juniper Neighborhood Referral";
const LEAD_MATCH_CONTACT_ID = "fd410000-0000-4000-8000-000000000001";
const NEW_CLIENT_NAME = "Juniper Neighborhood Customer";
const EXISTING_CLIENT_OPPORTUNITY = "Juniper Existing Customer Expansion";
const SOURCE_SUBMISSION_ID = "controlled-pilot-browser-submission-001";
const sourceKeyPair = generateKeyPairSync("ed25519");
const sourcePublicKeyBase64 = sourceKeyPair.publicKey
  .export({ type: "spki", format: "der" }).subarray(-32).toString("base64");
let sourceKey = "";

const FIXTURE_USER_IDS = [
  PROVIDER_OWNER.id,
  ASSIGNED_OPERATOR.id,
  UNAUTHORIZED_OPERATOR.id,
  CLIENT_OWNER.id,
];
const FIXTURE_ORGANIZATION_IDS = [PROVIDER.id, MANAGED_CLIENT.id, UNRELATED_CLIENT.id];
const INTERNAL_IDENTIFIER = /(?:msp1_|org1_|[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}|relationship_id|assignment_id|operation_id)/iu;

function sqlList(values: readonly string[]): string {
  return values.map((value) => `'${value}'::uuid`).join(",");
}

function runSql(sql: string): string {
  if (process.env.ATLAS_ACCEPTANCE_DATABASE_TARGET === "linked-preview") {
    return runHostedPreviewSql(sql);
  }
  const result = spawnSync("docker", [
    "exec", "-i", "supabase_db_atlas-app", "psql", "-U", "postgres",
    "-d", "postgres", "-v", "ON_ERROR_STOP=1", "-Atq",
  ], { input: sql, encoding: "utf8", windowsHide: true });
  if (result.status !== 0) {
    throw new Error(`Managed-service browser fixture failed: ${result.stderr || result.stdout}`);
  }
  return result.stdout.trim();
}

function setupPlatformFixture(): void {
  runSql(`begin;
    insert into auth.users(
      id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,
      confirmation_token,recovery_token,email_change_token_new,email_change,
      raw_app_meta_data,raw_user_meta_data,created_at,updated_at
    ) values
      ('${PROVIDER_OWNER.id}'::uuid,'00000000-0000-0000-0000-000000000000'::uuid,
       'authenticated','authenticated','${PROVIDER_OWNER.email}',extensions.crypt('${PASSWORD}',extensions.gen_salt('bf')),now(),'','','','',
       '{"provider":"email","providers":["email"]}'::jsonb,'{"display_name":"${PROVIDER_OWNER.name}"}'::jsonb,now(),now()),
      ('${ASSIGNED_OPERATOR.id}'::uuid,'00000000-0000-0000-0000-000000000000'::uuid,
       'authenticated','authenticated','${ASSIGNED_OPERATOR.email}',extensions.crypt('${PASSWORD}',extensions.gen_salt('bf')),now(),'','','','',
       '{"provider":"email","providers":["email"]}'::jsonb,'{"display_name":"${ASSIGNED_OPERATOR.name}"}'::jsonb,now(),now()),
      ('${UNAUTHORIZED_OPERATOR.id}'::uuid,'00000000-0000-0000-0000-000000000000'::uuid,
       'authenticated','authenticated','${UNAUTHORIZED_OPERATOR.email}',extensions.crypt('${PASSWORD}',extensions.gen_salt('bf')),now(),'','','','',
       '{"provider":"email","providers":["email"]}'::jsonb,'{"display_name":"${UNAUTHORIZED_OPERATOR.name}"}'::jsonb,now(),now()),
      ('${CLIENT_OWNER.id}'::uuid,'00000000-0000-0000-0000-000000000000'::uuid,
       'authenticated','authenticated','${CLIENT_OWNER.email}',extensions.crypt('${PASSWORD}',extensions.gen_salt('bf')),now(),'','','','',
       '{"provider":"email","providers":["email"]}'::jsonb,'{"display_name":"${CLIENT_OWNER.name}"}'::jsonb,now(),now());
    insert into auth.identities(id,user_id,provider_id,identity_data,provider,last_sign_in_at,created_at,updated_at)
    select actor.id,actor.id,actor.id::text,
      pg_catalog.jsonb_build_object('sub',actor.id::text,'email',actor.email),
      'email',now(),now(),now()
    from auth.users actor where actor.id in (${sqlList(FIXTURE_USER_IDS)});
    insert into public.organizations(id,name,timezone,timezone_confirmed,status) values
      ('${PROVIDER.id}'::uuid,'${PROVIDER.name}','America/Chicago',true,'active'),
      ('${UNRELATED_CLIENT.id}'::uuid,'${UNRELATED_CLIENT.name}','America/Los_Angeles',true,'active');
    insert into public.profiles(id,display_name,normalized_email,active_organization_id,status) values
      ('${PROVIDER_OWNER.id}'::uuid,'${PROVIDER_OWNER.name}','${PROVIDER_OWNER.email}','${PROVIDER.id}'::uuid,'active'),
      ('${ASSIGNED_OPERATOR.id}'::uuid,'${ASSIGNED_OPERATOR.name}','${ASSIGNED_OPERATOR.email}','${PROVIDER.id}'::uuid,'active'),
      ('${UNAUTHORIZED_OPERATOR.id}'::uuid,'${UNAUTHORIZED_OPERATOR.name}','${UNAUTHORIZED_OPERATOR.email}','${PROVIDER.id}'::uuid,'active');
    insert into public.organization_memberships(id,organization_id,user_id,role,status) values
      ('${PROVIDER_OWNER_MEMBERSHIP_ID}'::uuid,'${PROVIDER.id}'::uuid,'${PROVIDER_OWNER.id}'::uuid,'owner','active'),
      ('${ASSIGNED_OPERATOR_MEMBERSHIP_ID}'::uuid,'${PROVIDER.id}'::uuid,'${ASSIGNED_OPERATOR.id}'::uuid,'administrator','active'),
      ('${UNAUTHORIZED_OPERATOR_MEMBERSHIP_ID}'::uuid,'${PROVIDER.id}'::uuid,'${UNAUTHORIZED_OPERATOR.id}'::uuid,'salesperson','active');
    insert into public.platform_managed_client_provisioners(id,user_id,provider_organization_id,status)
    values ('${PLATFORM_PROVISIONER_ID}'::uuid,'${PROVIDER_OWNER.id}'::uuid,'${PROVIDER.id}'::uuid,'active');
    commit;`);
}

function signedPilotSubmission(payload: Record<string, unknown>, signedAt: string) {
  const body = JSON.stringify(payload);
  const signedBytes = Buffer.concat([
    Buffer.from(`atlas-ed25519-v1\n${sourceKey}\n${signedAt}\n`, "utf8"),
    Buffer.from(body, "utf8"),
  ]);
  return { data: body, headers: {
    "content-type": "application/json",
    "x-atlas-signature-version": "atlas-ed25519-v1",
    "x-atlas-source": sourceKey,
    "x-atlas-signed-at": signedAt,
    "x-atlas-signature": sign(null, signedBytes, sourceKeyPair.privateKey).toString("base64"),
  } };
}

function setAssignedOperatorScopes(
  scopes: readonly ("client_core" | "sales" | "service_delivery" | "client_requests" | "reporting")[],
): void {
  const allowed = new Set([
    "client_core", "sales", "service_delivery", "client_requests", "reporting",
  ]);
  if (scopes.length === 0 || scopes.some((scope) => !allowed.has(scope))) {
    throw new Error("Managed-service browser fixture received invalid delegated scopes.");
  }
  const canonicalScopes = [...new Set(scopes)].sort();
  if (canonicalScopes.length !== scopes.length) {
    throw new Error("Managed-service browser fixture received duplicate delegated scopes.");
  }
  const sqlScopes = canonicalScopes.map((scope) => `'${scope}'`).join(",");
  runSql(`begin; set local session_replication_role=replica;
    update public.managed_service_operator_assignments
    set scopes=array[${sqlScopes}]::public.managed_service_scope[]
    where provider_organization_id='${PROVIDER.id}'::uuid
      and client_organization_id='${MANAGED_CLIENT.id}'::uuid
      and operator_user_id='${ASSIGNED_OPERATOR.id}'::uuid;
    update public.managed_service_relationships
    set scopes=array[${sqlScopes}]::public.managed_service_scope[]
    where provider_organization_id='${PROVIDER.id}'::uuid
      and client_organization_id='${MANAGED_CLIENT.id}'::uuid;
    set local session_replication_role=origin; commit;`);
}

async function useNextOperationId(page: Page, operationId: string): Promise<void> {
  await page.evaluate((fixedOperationId) => {
    Object.defineProperty(Crypto.prototype, "randomUUID", {
      configurable: true,
      value: () => fixedOperationId,
    });
  }, operationId);
}

function clientLocalDate(offset: number): string {
  if (!Number.isSafeInteger(offset) || Math.abs(offset) > 30) {
    throw new Error("Managed-service browser date offset is invalid.");
  }
  return runSql(`
    select ((statement_timestamp() at time zone 'America/New_York')::date
      + (${offset}))::text;
  `);
}

function verifyFixtureIdsAreAvailable(): void {
  const collisionCount = runSql(`
    select
      (select count(*) from auth.users
       where id in (${sqlList(FIXTURE_USER_IDS)}))
      + (select count(*) from public.organizations
         where id in (${sqlList(FIXTURE_ORGANIZATION_IDS)}))
      + (select count(*) from public.organization_memberships
         where id in (
           '${PROVIDER_OWNER_MEMBERSHIP_ID}'::uuid,
           '${ASSIGNED_OPERATOR_MEMBERSHIP_ID}'::uuid,
           '${UNAUTHORIZED_OPERATOR_MEMBERSHIP_ID}'::uuid,
           '${MANAGED_CLIENT.membershipId}'::uuid,
           '${UNRELATED_CLIENT.membershipId}'::uuid
         ))
      + (select count(*) from public.clients
         where id in ('${MANAGED_CLIENT.clientId}'::uuid, '${UNRELATED_CLIENT.clientId}'::uuid))
      + (select count(*) from public.service_definitions
         where id='${SERVICE_DEFINITION_ID}'::uuid)
      + (select count(*) from public.client_services
         where id='${CLIENT_SERVICE_ID}'::uuid)
      + (select count(*) from public.service_obligations
         where id='${SERVICE_OBLIGATION_ID}'::uuid)
      + (select count(*) from public.service_obligation_occurrences
         where id='${SERVICE_OCCURRENCE_ID}'::uuid)
      + (select count(*) from public.service_delivery_playbooks
         where id='${HANDOFF_PLAYBOOK_ID}'::uuid)
      + (select count(*) from public.service_delivery_playbook_versions
         where id='${HANDOFF_PLAYBOOK_VERSION_ID}'::uuid)
      + (select count(*) from public.service_delivery_playbook_obligation_templates
         where id='${HANDOFF_TEMPLATE_ID}'::uuid)
      + (select count(*) from public.won_sale_onboarding_operations
         where operation_id in (
           '${SOLD_SERVICES_DECISION_OPERATION_ID}'::uuid,
           '${SERVICE_HANDOFF_OPERATION_ID}'::uuid,
           '${NO_ONBOARDING_DECISION_OPERATION_ID}'::uuid
         ))
      + (select count(*) from public.service_delivery_playbook_operations
         where operation_id=public.won_sale_onboarding_child_operation_id(
           '${SERVICE_HANDOFF_OPERATION_ID}'::uuid, 'playbook:apply'
         ))
      + (select count(*) from public.managed_service_control_operations
         where operation_id='${PROVISION_OPERATION_ID}'::uuid);
  `);
  if (collisionCount !== "0") {
    throw new Error("Managed-service browser fixture identifiers are already in use.");
  }
}

function cleanupFixture(): void {
  runSql(`
    begin;
    set local session_replication_role=replica;
    create temporary table atlas_handoff_opportunity_ids(id uuid primary key) on commit drop;
    insert into atlas_handoff_opportunity_ids(id)
    select distinct operation.opportunity_id
    from public.won_sale_onboarding_operations as operation
    where operation.organization_id='${MANAGED_CLIENT.id}'::uuid
      and operation.operation_id in (
        '${SOLD_SERVICES_DECISION_OPERATION_ID}'::uuid,
        '${SERVICE_HANDOFF_OPERATION_ID}'::uuid,
        '${NO_ONBOARDING_DECISION_OPERATION_ID}'::uuid
      );
    create temporary table atlas_handoff_applications(
      id uuid primary key,
      client_service_id uuid not null
    ) on commit drop;
    insert into atlas_handoff_applications(id, client_service_id)
    select application.id, application.client_service_id
    from public.service_delivery_playbook_operations as operation
    join public.service_delivery_playbook_events as event
      on event.organization_id=operation.organization_id
      and event.id=operation.event_id
    join public.service_delivery_playbook_applications as application
      on application.organization_id=event.organization_id
      and application.id=event.application_id
    where operation.organization_id='${MANAGED_CLIENT.id}'::uuid
      and operation.operation_id=public.won_sale_onboarding_child_operation_id(
        '${SERVICE_HANDOFF_OPERATION_ID}'::uuid, 'playbook:apply'
      );
    create temporary table atlas_handoff_obligation_ids(id uuid primary key) on commit drop;
    insert into atlas_handoff_obligation_ids(id)
    select application_obligation.service_obligation_id
    from public.service_delivery_playbook_application_obligations as application_obligation
    where application_obligation.organization_id='${MANAGED_CLIENT.id}'::uuid
      and application_obligation.application_id in (
        select id from atlas_handoff_applications
      );
    update public.profiles
    set active_organization_id=null,
        active_managed_service_assignment_id=null
    where id in (${sqlList(FIXTURE_USER_IDS)});

    delete from public.trusted_website_lead_intake_events
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.trusted_website_lead_intakes
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.trusted_website_lead_source_health
    where source_id in (select id from public.trusted_website_lead_sources
      where organization_id='${MANAGED_CLIENT.id}'::uuid);
    delete from public.trusted_website_lead_source_events
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.trusted_website_lead_source_operations
    where source_id in (select id from public.trusted_website_lead_sources
      where organization_id='${MANAGED_CLIENT.id}'::uuid);
    delete from public.trusted_website_lead_sources
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.client_access_invitation_accept_operations
    where invitation_id in (select id from public.client_access_invitations
      where organization_id='${MANAGED_CLIENT.id}'::uuid);
    delete from public.client_access_invitation_issue_operations
    where invitation_id in (select id from public.client_access_invitations
      where organization_id='${MANAGED_CLIENT.id}'::uuid);
    delete from public.client_access_invitation_events
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.client_access_invitations
    where organization_id='${MANAGED_CLIENT.id}'::uuid;

    delete from public.client_service_report_operations
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.client_service_report_events
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.client_service_report_snapshots
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.client_service_reports
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.managed_lead_conversion_operations
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.managed_lead_conversion_events
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.won_sale_onboarding_operations
    where organization_id='${MANAGED_CLIENT.id}'::uuid
      and operation_id in (
        '${SOLD_SERVICES_DECISION_OPERATION_ID}'::uuid,
        '${SERVICE_HANDOFF_OPERATION_ID}'::uuid,
        '${NO_ONBOARDING_DECISION_OPERATION_ID}'::uuid
      );
    delete from public.won_sale_onboarding_events
    where organization_id='${MANAGED_CLIENT.id}'::uuid
      and opportunity_id in (select id from atlas_handoff_opportunity_ids);
    delete from public.won_sale_service_handoffs
    where organization_id='${MANAGED_CLIENT.id}'::uuid
      and opportunity_id in (select id from atlas_handoff_opportunity_ids);
    delete from public.won_sale_onboarding_decision_services
    where organization_id='${MANAGED_CLIENT.id}'::uuid
      and opportunity_id in (select id from atlas_handoff_opportunity_ids);
    delete from public.won_sale_onboarding_decisions
    where organization_id='${MANAGED_CLIENT.id}'::uuid
      and opportunity_id in (select id from atlas_handoff_opportunity_ids);
    delete from public.general_sales_opportunity_operations
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.general_sales_won_client_linkages as linkage
    where linkage.organization_id='${MANAGED_CLIENT.id}'::uuid
      and linkage.opportunity_id in (
        select opportunity.id from public.general_sales_opportunities as opportunity
        where opportunity.organization_id='${MANAGED_CLIENT.id}'::uuid
          and opportunity.title in ('${LEAD_BUSINESS_NAME}', '${EXISTING_CLIENT_OPPORTUNITY}')
      );
    delete from public.general_sales_opportunity_events
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.general_sales_opportunity_service_interests
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.general_sales_opportunities
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.managed_lead_operations
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.managed_lead_contact_attempts
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.managed_leads
    where organization_id='${MANAGED_CLIENT.id}'::uuid;

    delete from public.managed_client_provisioning_operations
    where provisioning_id in (select id from public.managed_client_provisionings
      where client_organization_id='${MANAGED_CLIENT.id}'::uuid);
    delete from public.managed_client_provisionings
    where client_organization_id='${MANAGED_CLIENT.id}'::uuid;

    delete from public.managed_service_control_operations
    where actor_user_id in (${sqlList(FIXTURE_USER_IDS)})
       or relationship_id in (
         select id from public.managed_service_relationships
         where provider_organization_id='${PROVIDER.id}'::uuid
            or client_organization_id in (
              '${MANAGED_CLIENT.id}'::uuid, '${UNRELATED_CLIENT.id}'::uuid
            )
       );
    delete from public.managed_service_events
    where actor_user_id in (${sqlList(FIXTURE_USER_IDS)})
       or provider_organization_id='${PROVIDER.id}'::uuid
       or client_organization_id in (
         '${MANAGED_CLIENT.id}'::uuid, '${UNRELATED_CLIENT.id}'::uuid
       );
    delete from public.managed_service_operator_assignments
    where provider_organization_id='${PROVIDER.id}'::uuid
       or client_organization_id in (
         '${MANAGED_CLIENT.id}'::uuid, '${UNRELATED_CLIENT.id}'::uuid
       );
    delete from public.managed_service_relationships
    where provider_organization_id='${PROVIDER.id}'::uuid
       or client_organization_id in (
         '${MANAGED_CLIENT.id}'::uuid, '${UNRELATED_CLIENT.id}'::uuid
       );
    delete from public.service_occurrence_operation_results
    where occurrence_id='${SERVICE_OCCURRENCE_ID}'::uuid;
    delete from public.service_occurrence_operations
    where occurrence_id='${SERVICE_OCCURRENCE_ID}'::uuid
       or service_obligation_id='${SERVICE_OBLIGATION_ID}'::uuid;
    delete from public.service_occurrence_resolution_evidence
    where occurrence_id='${SERVICE_OCCURRENCE_ID}'::uuid;
    delete from public.service_obligation_occurrences
    where id='${SERVICE_OCCURRENCE_ID}'::uuid;
    delete from public.service_delivery_playbook_operations
    where organization_id='${MANAGED_CLIENT.id}'::uuid
      and operation_id=public.won_sale_onboarding_child_operation_id(
        '${SERVICE_HANDOFF_OPERATION_ID}'::uuid, 'playbook:apply'
      );
    delete from public.service_delivery_playbook_events
    where organization_id='${MANAGED_CLIENT.id}'::uuid
      and application_id in (select id from atlas_handoff_applications);
    delete from public.service_delivery_playbook_application_obligations
    where organization_id='${MANAGED_CLIENT.id}'::uuid
      and application_id in (select id from atlas_handoff_applications);
    delete from public.service_delivery_playbook_application_requests
    where organization_id='${MANAGED_CLIENT.id}'::uuid
      and application_id in (select id from atlas_handoff_applications);
    delete from public.service_delivery_playbook_applications
    where organization_id='${MANAGED_CLIENT.id}'::uuid
      and id in (select id from atlas_handoff_applications);
    delete from public.service_obligation_operations
    where organization_id='${MANAGED_CLIENT.id}'::uuid
      and service_obligation_id in (select id from atlas_handoff_obligation_ids);
    delete from public.service_obligation_events
    where organization_id='${MANAGED_CLIENT.id}'::uuid
      and service_obligation_id in (select id from atlas_handoff_obligation_ids);
    delete from public.service_obligations
    where organization_id='${MANAGED_CLIENT.id}'::uuid
      and id in (select id from atlas_handoff_obligation_ids);
    delete from public.client_service_operations
    where organization_id='${MANAGED_CLIENT.id}'::uuid
      and client_service_id in (
        select client_service_id from atlas_handoff_applications
      );
    delete from public.client_service_events
    where organization_id='${MANAGED_CLIENT.id}'::uuid
      and client_service_id in (
        select client_service_id from atlas_handoff_applications
      );
    delete from public.client_services
    where organization_id='${MANAGED_CLIENT.id}'::uuid
      and id in (select client_service_id from atlas_handoff_applications);
    delete from public.service_delivery_playbook_obligation_templates
    where organization_id='${MANAGED_CLIENT.id}'::uuid
      and id='${HANDOFF_TEMPLATE_ID}'::uuid;
    delete from public.service_delivery_playbook_versions
    where organization_id='${MANAGED_CLIENT.id}'::uuid
      and id='${HANDOFF_PLAYBOOK_VERSION_ID}'::uuid;
    delete from public.service_delivery_playbooks
    where organization_id='${MANAGED_CLIENT.id}'::uuid
      and id='${HANDOFF_PLAYBOOK_ID}'::uuid;
    delete from public.service_obligation_events
    where service_obligation_id='${SERVICE_OBLIGATION_ID}'::uuid;
    delete from public.service_obligations
    where id='${SERVICE_OBLIGATION_ID}'::uuid;
    delete from public.client_service_events
    where client_service_id='${CLIENT_SERVICE_ID}'::uuid;
    delete from public.client_services
    where id='${CLIENT_SERVICE_ID}'::uuid;
    delete from public.service_definitions
    where id='${SERVICE_DEFINITION_ID}'::uuid
      and organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.client_contact_purposes as purpose
    where purpose.organization_id='${MANAGED_CLIENT.id}'::uuid
      and purpose.contact_id in (
        select contact.id from public.advertiser_contacts as contact
        where contact.organization_id='${MANAGED_CLIENT.id}'::uuid
          and (contact.id='${LEAD_MATCH_CONTACT_ID}'::uuid
            or contact.client_id in (
              select client.id from public.clients as client
              where client.organization_id='${MANAGED_CLIENT.id}'::uuid
                and client.name='${NEW_CLIENT_NAME}'
            ))
      );
    delete from public.advertiser_contacts as contact
    where contact.organization_id='${MANAGED_CLIENT.id}'::uuid
      and (contact.id='${LEAD_MATCH_CONTACT_ID}'::uuid
        or contact.client_id in (
          select client.id from public.clients as client
          where client.organization_id='${MANAGED_CLIENT.id}'::uuid
            and client.name='${NEW_CLIENT_NAME}'
        ));
    delete from public.client_operations as operation
    where operation.organization_id='${MANAGED_CLIENT.id}'::uuid
      and operation.client_id in (
        select client.id from public.clients as client
        where client.organization_id='${MANAGED_CLIENT.id}'::uuid
          and client.name='${NEW_CLIENT_NAME}'
      );
    delete from public.client_events as event
    where event.organization_id='${MANAGED_CLIENT.id}'::uuid
      and event.client_id in (
        select client.id from public.clients as client
        where client.organization_id='${MANAGED_CLIENT.id}'::uuid
          and client.name='${NEW_CLIENT_NAME}'
      );
    delete from public.clients
    where (id in ('${MANAGED_CLIENT.clientId}'::uuid, '${UNRELATED_CLIENT.clientId}'::uuid)
      and organization_id in ('${MANAGED_CLIENT.id}'::uuid, '${UNRELATED_CLIENT.id}'::uuid))
      or (organization_id='${MANAGED_CLIENT.id}'::uuid and name='${NEW_CLIENT_NAME}');
    delete from public.organization_direct_mail_entitlements
    where organization_id in (${sqlList(FIXTURE_ORGANIZATION_IDS)});
    delete from public.organization_client_operations_entitlements
    where organization_id in (${sqlList(FIXTURE_ORGANIZATION_IDS)});
    delete from public.platform_managed_client_provisioners
    where id='${PLATFORM_PROVISIONER_ID}'::uuid
      or user_id in (${sqlList(FIXTURE_USER_IDS)});
    delete from public.organization_memberships
    where organization_id in (${sqlList(FIXTURE_ORGANIZATION_IDS)});
    delete from public.organizations
    where id in (${sqlList(FIXTURE_ORGANIZATION_IDS)});
    delete from public.profiles
    where id in (${sqlList(FIXTURE_USER_IDS)});
    set local session_replication_role=origin;
    delete from auth.users
    where id in (${sqlList(FIXTURE_USER_IDS)});
    commit;

    do $verify$
    begin
      if exists (
        select 1 from auth.users
        where id in (${sqlList(FIXTURE_USER_IDS)})
      ) or exists (
        select 1 from public.trusted_website_lead_sources
        where organization_id='${MANAGED_CLIENT.id}'::uuid
      ) or exists (
        select 1 from public.trusted_website_lead_intakes
        where organization_id='${MANAGED_CLIENT.id}'::uuid
      ) or exists (
        select 1 from public.client_access_invitations
        where organization_id='${MANAGED_CLIENT.id}'::uuid
      ) or exists (
        select 1 from public.managed_client_provisionings
        where client_organization_id='${MANAGED_CLIENT.id}'::uuid
      ) or exists (
        select 1 from public.platform_managed_client_provisioners
        where id='${PLATFORM_PROVISIONER_ID}'::uuid
      ) or exists (
        select 1 from public.profiles where id in (${sqlList(FIXTURE_USER_IDS)})
      ) or exists (
        select 1 from public.organizations
        where id in (${sqlList(FIXTURE_ORGANIZATION_IDS)})
      ) or exists (
        select 1 from public.organization_memberships
        where organization_id in (${sqlList(FIXTURE_ORGANIZATION_IDS)})
      ) or exists (
        select 1 from public.clients
        where id in ('${MANAGED_CLIENT.clientId}'::uuid, '${UNRELATED_CLIENT.clientId}'::uuid)
      ) or exists (
        select 1 from public.service_definitions
        where id='${SERVICE_DEFINITION_ID}'::uuid
      ) or exists (
        select 1 from public.client_services where id='${CLIENT_SERVICE_ID}'::uuid
      ) or exists (
        select 1 from public.service_obligations where id='${SERVICE_OBLIGATION_ID}'::uuid
      ) or exists (
        select 1 from public.service_obligation_occurrences where id='${SERVICE_OCCURRENCE_ID}'::uuid
      ) or exists (
        select 1 from public.service_obligation_events
        where service_obligation_id='${SERVICE_OBLIGATION_ID}'::uuid
      ) or exists (
        select 1 from public.client_service_events
        where client_service_id='${CLIENT_SERVICE_ID}'::uuid
      ) or exists (
        select 1 from public.organization_direct_mail_entitlements
        where organization_id in (${sqlList(FIXTURE_ORGANIZATION_IDS)})
      ) or exists (
        select 1 from public.organization_client_operations_entitlements
        where organization_id in (${sqlList(FIXTURE_ORGANIZATION_IDS)})
      ) or exists (
        select 1 from public.client_service_reports
        where organization_id='${MANAGED_CLIENT.id}'::uuid
      ) or exists (
        select 1 from public.client_service_report_snapshots
        where organization_id='${MANAGED_CLIENT.id}'::uuid
      ) or exists (
        select 1 from public.client_service_report_events
        where organization_id='${MANAGED_CLIENT.id}'::uuid
      ) or exists (
        select 1 from public.client_service_report_operations
        where organization_id='${MANAGED_CLIENT.id}'::uuid
      ) or exists (
        select 1 from public.managed_lead_conversion_operations
        where organization_id='${MANAGED_CLIENT.id}'::uuid
      ) or exists (
        select 1 from public.managed_lead_conversion_events
        where organization_id='${MANAGED_CLIENT.id}'::uuid
      ) or exists (
        select 1 from public.general_sales_opportunities
        where organization_id='${MANAGED_CLIENT.id}'::uuid
      ) or exists (
        select 1 from public.general_sales_opportunity_events
        where organization_id='${MANAGED_CLIENT.id}'::uuid
      ) or exists (
        select 1 from public.general_sales_opportunity_operations
        where organization_id='${MANAGED_CLIENT.id}'::uuid
      ) or exists (
        select 1 from public.general_sales_won_client_linkages
        where organization_id='${MANAGED_CLIENT.id}'::uuid
      ) or exists (
        select 1 from public.won_sale_onboarding_operations
        where operation_id in (
          '${SOLD_SERVICES_DECISION_OPERATION_ID}'::uuid,
          '${SERVICE_HANDOFF_OPERATION_ID}'::uuid,
          '${NO_ONBOARDING_DECISION_OPERATION_ID}'::uuid
        )
      ) or exists (
        select 1 from public.won_sale_onboarding_decisions as decision
        join public.general_sales_opportunities as opportunity
          on opportunity.organization_id=decision.organization_id
          and opportunity.id=decision.opportunity_id
        where decision.organization_id='${MANAGED_CLIENT.id}'::uuid
          and opportunity.title in ('${LEAD_BUSINESS_NAME}', '${EXISTING_CLIENT_OPPORTUNITY}')
      ) or exists (
        select 1 from public.service_delivery_playbooks
        where id='${HANDOFF_PLAYBOOK_ID}'::uuid
      ) or exists (
        select 1 from public.service_delivery_playbook_versions
        where id='${HANDOFF_PLAYBOOK_VERSION_ID}'::uuid
      ) or exists (
        select 1 from public.service_delivery_playbook_applications
        where playbook_version_id='${HANDOFF_PLAYBOOK_VERSION_ID}'::uuid
      ) or exists (
        select 1 from public.client_services as client_service
        join public.clients as client
          on client.organization_id=client_service.organization_id
          and client.id=client_service.client_id
        where client_service.organization_id='${MANAGED_CLIENT.id}'::uuid
          and client_service.service_definition_id='${SERVICE_DEFINITION_ID}'::uuid
          and client.name='${NEW_CLIENT_NAME}'
      ) or exists (
        select 1 from public.managed_leads
        where organization_id='${MANAGED_CLIENT.id}'::uuid
      ) or exists (
        select 1 from public.managed_lead_contact_attempts
        where organization_id='${MANAGED_CLIENT.id}'::uuid
      ) or exists (
        select 1 from public.managed_lead_operations
        where organization_id='${MANAGED_CLIENT.id}'::uuid
      ) or exists (
        select 1 from public.advertiser_contacts
        where organization_id='${MANAGED_CLIENT.id}'::uuid
          and (id='${LEAD_MATCH_CONTACT_ID}'::uuid
            or client_id in (
              select id from public.clients
              where organization_id='${MANAGED_CLIENT.id}'::uuid
                and name='${NEW_CLIENT_NAME}'
            ))
      ) or exists (
        select 1 from public.managed_service_relationships
        where provider_organization_id='${PROVIDER.id}'::uuid
           or client_organization_id in (
             '${MANAGED_CLIENT.id}'::uuid, '${UNRELATED_CLIENT.id}'::uuid
           )
      ) or exists (
        select 1 from public.managed_service_operator_assignments
        where operator_user_id in (${sqlList(FIXTURE_USER_IDS)})
      ) or exists (
        select 1 from public.managed_service_events
        where actor_user_id in (${sqlList(FIXTURE_USER_IDS)})
           or provider_organization_id='${PROVIDER.id}'::uuid
           or client_organization_id in (
             '${MANAGED_CLIENT.id}'::uuid, '${UNRELATED_CLIENT.id}'::uuid
           )
      ) or exists (
        select 1 from public.managed_service_control_operations
        where actor_user_id in (${sqlList(FIXTURE_USER_IDS)})
           or operation_id='${PROVISION_OPERATION_ID}'::uuid
      ) then
        raise exception 'MANAGED_SERVICE_BROWSER_RESIDUE';
      end if;
    end
    $verify$;
  `);
}

function setupFixture(): void {
  runSql(`
    begin;
    insert into auth.users(
      id, instance_id, aud, role, email, encrypted_password,
      email_confirmed_at, confirmation_token, recovery_token,
      email_change_token_new, email_change,
      raw_app_meta_data, raw_user_meta_data,
      created_at, updated_at
    ) values
      ('${PROVIDER_OWNER.id}'::uuid, '00000000-0000-0000-0000-000000000000'::uuid,
       'authenticated', 'authenticated', '${PROVIDER_OWNER.email}',
       extensions.crypt('${PASSWORD}', extensions.gen_salt('bf')), now(),
       '', '', '', '',
       '{"provider":"email","providers":["email"]}'::jsonb,
       '{"display_name":"${PROVIDER_OWNER.name}"}'::jsonb, now(), now()),
      ('${ASSIGNED_OPERATOR.id}'::uuid, '00000000-0000-0000-0000-000000000000'::uuid,
       'authenticated', 'authenticated', '${ASSIGNED_OPERATOR.email}',
       extensions.crypt('${PASSWORD}', extensions.gen_salt('bf')), now(),
       '', '', '', '',
       '{"provider":"email","providers":["email"]}'::jsonb,
       '{"display_name":"${ASSIGNED_OPERATOR.name}"}'::jsonb, now(), now()),
      ('${UNAUTHORIZED_OPERATOR.id}'::uuid, '00000000-0000-0000-0000-000000000000'::uuid,
       'authenticated', 'authenticated', '${UNAUTHORIZED_OPERATOR.email}',
       extensions.crypt('${PASSWORD}', extensions.gen_salt('bf')), now(),
       '', '', '', '',
       '{"provider":"email","providers":["email"]}'::jsonb,
       '{"display_name":"${UNAUTHORIZED_OPERATOR.name}"}'::jsonb, now(), now()),
      ('${CLIENT_OWNER.id}'::uuid, '00000000-0000-0000-0000-000000000000'::uuid,
       'authenticated', 'authenticated', '${CLIENT_OWNER.email}',
       extensions.crypt('${PASSWORD}', extensions.gen_salt('bf')), now(),
       '', '', '', '',
       '{"provider":"email","providers":["email"]}'::jsonb,
       '{"display_name":"${CLIENT_OWNER.name}"}'::jsonb, now(), now())
    on conflict (id) do nothing;

    insert into auth.identities(
      id, user_id, provider_id, identity_data, provider,
      last_sign_in_at, created_at, updated_at
    ) values
      ('${PROVIDER_OWNER.id}'::uuid, '${PROVIDER_OWNER.id}'::uuid, '${PROVIDER_OWNER.id}',
       '{"sub":"${PROVIDER_OWNER.id}","email":"${PROVIDER_OWNER.email}"}'::jsonb,
       'email', now(), now(), now()),
      ('${ASSIGNED_OPERATOR.id}'::uuid, '${ASSIGNED_OPERATOR.id}'::uuid, '${ASSIGNED_OPERATOR.id}',
       '{"sub":"${ASSIGNED_OPERATOR.id}","email":"${ASSIGNED_OPERATOR.email}"}'::jsonb,
       'email', now(), now(), now()),
      ('${UNAUTHORIZED_OPERATOR.id}'::uuid, '${UNAUTHORIZED_OPERATOR.id}'::uuid, '${UNAUTHORIZED_OPERATOR.id}',
       '{"sub":"${UNAUTHORIZED_OPERATOR.id}","email":"${UNAUTHORIZED_OPERATOR.email}"}'::jsonb,
       'email', now(), now(), now()),
      ('${CLIENT_OWNER.id}'::uuid, '${CLIENT_OWNER.id}'::uuid, '${CLIENT_OWNER.id}',
       '{"sub":"${CLIENT_OWNER.id}","email":"${CLIENT_OWNER.email}"}'::jsonb,
       'email', now(), now(), now())
    on conflict (provider_id, provider) do nothing;

    insert into public.organizations(id, name, timezone, timezone_confirmed, status) values
      ('${PROVIDER.id}'::uuid, '${PROVIDER.name}', 'America/Chicago', true, 'active'),
      ('${MANAGED_CLIENT.id}'::uuid, '${MANAGED_CLIENT.name}', 'America/New_York', true, 'active'),
      ('${UNRELATED_CLIENT.id}'::uuid, '${UNRELATED_CLIENT.name}', 'America/Los_Angeles', true, 'active')
    on conflict (id) do nothing;
    insert into public.profiles(
      id, display_name, normalized_email, active_organization_id, status
    ) values
      ('${PROVIDER_OWNER.id}'::uuid, '${PROVIDER_OWNER.name}', '${PROVIDER_OWNER.email}', '${PROVIDER.id}'::uuid, 'active'),
      ('${ASSIGNED_OPERATOR.id}'::uuid, '${ASSIGNED_OPERATOR.name}', '${ASSIGNED_OPERATOR.email}', '${PROVIDER.id}'::uuid, 'active'),
      ('${UNAUTHORIZED_OPERATOR.id}'::uuid, '${UNAUTHORIZED_OPERATOR.name}', '${UNAUTHORIZED_OPERATOR.email}', '${PROVIDER.id}'::uuid, 'active'),
      ('${CLIENT_OWNER.id}'::uuid, '${CLIENT_OWNER.name}', '${CLIENT_OWNER.email}', '${MANAGED_CLIENT.id}'::uuid, 'active')
    on conflict (id) do nothing;
    insert into public.organization_memberships(
      id, organization_id, user_id, role, status
    ) values
      ('${PROVIDER_OWNER_MEMBERSHIP_ID}'::uuid, '${PROVIDER.id}'::uuid, '${PROVIDER_OWNER.id}'::uuid, 'owner', 'active'),
      ('${ASSIGNED_OPERATOR_MEMBERSHIP_ID}'::uuid, '${PROVIDER.id}'::uuid, '${ASSIGNED_OPERATOR.id}'::uuid, 'administrator', 'active'),
      ('${UNAUTHORIZED_OPERATOR_MEMBERSHIP_ID}'::uuid, '${PROVIDER.id}'::uuid, '${UNAUTHORIZED_OPERATOR.id}'::uuid, 'salesperson', 'active'),
      ('${MANAGED_CLIENT.membershipId}'::uuid, '${MANAGED_CLIENT.id}'::uuid, '${CLIENT_OWNER.id}'::uuid, 'owner', 'active'),
      ('${UNRELATED_CLIENT.membershipId}'::uuid, '${UNRELATED_CLIENT.id}'::uuid, '${CLIENT_OWNER.id}'::uuid, 'owner', 'active')
    on conflict (organization_id, user_id) do nothing;
    insert into public.clients(
      id, organization_id, name, normalized_name, status,
      primary_account_owner_membership_id
    ) values
      ('${MANAGED_CLIENT.clientId}'::uuid, '${MANAGED_CLIENT.id}'::uuid,
       '${MANAGED_CLIENT.clientName}', pg_catalog.lower('${MANAGED_CLIENT.clientName}'),
       'active', '${MANAGED_CLIENT.membershipId}'::uuid),
      ('${UNRELATED_CLIENT.clientId}'::uuid, '${UNRELATED_CLIENT.id}'::uuid,
       '${UNRELATED_CLIENT.clientName}', pg_catalog.lower('${UNRELATED_CLIENT.clientName}'),
       'active', '${UNRELATED_CLIENT.membershipId}'::uuid);
    insert into public.advertiser_contacts(
      id, organization_id, advertiser_id, client_id, name, email,
      is_primary, status
    ) values (
      '${LEAD_MATCH_CONTACT_ID}'::uuid, '${MANAGED_CLIENT.id}'::uuid, null,
      '${MANAGED_CLIENT.clientId}'::uuid, 'Prior Referral Contact',
      'jordan.referral@example.test', true, 'active'
    );
    insert into public.service_definitions(
      id, organization_id, code, name, description, status
    ) values (
      '${SERVICE_DEFINITION_ID}'::uuid, '${MANAGED_CLIENT.id}'::uuid,
      'continuity_operations_review', '${SERVICE_NAME}',
      'Fictional recurring operational review for browser acceptance.', 'active'
    );
    insert into public.service_delivery_playbooks(
      id, organization_id, service_definition_id, created_by_membership_id
    ) values (
      '${HANDOFF_PLAYBOOK_ID}'::uuid, '${MANAGED_CLIENT.id}'::uuid,
      '${SERVICE_DEFINITION_ID}'::uuid, '${MANAGED_CLIENT.membershipId}'::uuid
    );
    insert into public.service_delivery_playbook_versions(
      id, organization_id, playbook_id, version_number, state, revision,
      name, created_by_membership_id
    ) values (
      '${HANDOFF_PLAYBOOK_VERSION_ID}'::uuid, '${MANAGED_CLIENT.id}'::uuid,
      '${HANDOFF_PLAYBOOK_ID}'::uuid, 1, 'draft', 1,
      'Continuity Handoff Standard', '${MANAGED_CLIENT.membershipId}'::uuid
    );
    select pg_catalog.set_config('atlas.service_playbook_mutation','allowed',true);
    insert into public.service_delivery_playbook_obligation_templates(
      id, organization_id, playbook_version_id, family_code, title,
      schedule_type, first_due_offset_days, completion_evidence_required,
      responsible_role, display_order
    ) values (
      '${HANDOFF_TEMPLATE_ID}'::uuid, '${MANAGED_CLIENT.id}'::uuid,
      '${HANDOFF_PLAYBOOK_VERSION_ID}'::uuid, 'sale_kickoff',
      'Complete sold Service kickoff', 'one_time', 0, true, 'owner', 1
    );
    update public.service_delivery_playbook_versions
    set state='active', revision=2,
        activated_by_membership_id='${MANAGED_CLIENT.membershipId}'::uuid,
        activated_at=pg_catalog.clock_timestamp(),
        updated_at=pg_catalog.clock_timestamp()
    where id='${HANDOFF_PLAYBOOK_VERSION_ID}'::uuid;
    select pg_catalog.set_config('atlas.service_playbook_mutation','',true);
    insert into public.client_services(
      id, organization_id, client_id, service_definition_id, status,
      primary_owner_membership_id, started_on
    ) values (
      '${CLIENT_SERVICE_ID}'::uuid, '${MANAGED_CLIENT.id}'::uuid,
      '${MANAGED_CLIENT.clientId}'::uuid, '${SERVICE_DEFINITION_ID}'::uuid,
      'active', '${MANAGED_CLIENT.membershipId}'::uuid, current_date - 30
    );
    insert into public.service_obligations(
      id, organization_id, client_service_id, code, title,
      status, schedule_type, anchor_on
    ) values (
      '${SERVICE_OBLIGATION_ID}'::uuid, '${MANAGED_CLIENT.id}'::uuid,
      '${CLIENT_SERVICE_ID}'::uuid, 'continuity_review',
      'Complete continuity operations review', 'active', 'weekly',
      (statement_timestamp() at time zone 'America/New_York')::date - 8
    );
    insert into public.client_service_events(
      organization_id, client_service_id, actor_membership_id,
      event_type, new_values, created_at
    ) values (
      '${MANAGED_CLIENT.id}'::uuid, '${CLIENT_SERVICE_ID}'::uuid,
      '${MANAGED_CLIENT.membershipId}'::uuid, 'activated', '{"status":"active"}',
      (((statement_timestamp() at time zone 'America/New_York')::date - 10)::timestamp
        at time zone 'America/New_York')
    );
    insert into public.service_obligation_events(
      organization_id, service_obligation_id, actor_membership_id,
      event_type, new_values, created_at
    ) values (
      '${MANAGED_CLIENT.id}'::uuid, '${SERVICE_OBLIGATION_ID}'::uuid,
      '${MANAGED_CLIENT.membershipId}'::uuid, 'activated', '{"status":"active"}',
      (((statement_timestamp() at time zone 'America/New_York')::date - 10)::timestamp
        at time zone 'America/New_York')
    );
    insert into public.service_obligation_occurrences(
      id, organization_id, service_obligation_id, client_service_id,
      scheduled_on, status, obligation_code_snapshot,
      obligation_title_snapshot, schedule_type_snapshot, anchor_on_snapshot
    ) values (
      '${SERVICE_OCCURRENCE_ID}'::uuid, '${MANAGED_CLIENT.id}'::uuid,
      '${SERVICE_OBLIGATION_ID}'::uuid, '${CLIENT_SERVICE_ID}'::uuid,
      (statement_timestamp() at time zone 'America/New_York')::date - 1,
      'open', 'continuity_review',
      'Complete continuity operations review', 'weekly',
      (statement_timestamp() at time zone 'America/New_York')::date - 8
    );
    insert into public.organization_direct_mail_entitlements(organization_id, enabled)
    values ('${MANAGED_CLIENT.id}'::uuid, false)
    on conflict (organization_id) do update set enabled=false;

    commit;
  `);
}

async function signIn(page: Page, email: string): Promise<void> {
  await page.goto("/login");
  await page.getByLabel("Email").fill(email);
  await page.getByLabel("Password").fill(PASSWORD);
  await page.getByRole("button", { name: "Sign in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/, { timeout: 30_000 });
}

async function expectCoarseDenial(page: Page, path: string): Promise<void> {
  await page.goto(path);
  await expect(page.getByText("This page could not be found.")).toBeVisible();
  await expect(page.locator("header")).toHaveCount(0);
}

async function expectClientHomeSalesAndOnboarding(page: Page): Promise<void> {
  const main = page.getByRole("main");
  const evidenceStatus = main.getByRole("region", { name: "Evidence status" });
  for (const source of ["New business", "New Services", "Requests", "Service delivery", "Reports"]) {
    await expect(evidenceStatus.getByText(source, { exact: true })).toBeVisible();
  }
  await expect(evidenceStatus.getByText("Available", { exact: true })).toHaveCount(5);
  await expect(main.getByRole("heading", { name: "New business", exact: true })).toBeVisible();
  await expect(main.getByText("304 received 1 new Lead in the last 30 days.", { exact: true }))
    .toBeVisible();
  await expect(main.getByText("2 Opportunities reached WON in the last 30 days.", { exact: true }))
    .toBeVisible();
  await expect(main.getByRole("heading", { name: "New Services", exact: true })).toBeVisible();
  await expect(main.getByText(`${SERVICE_NAME} is now active.`, { exact: true })).toBeVisible();
  await expect(main.getByText("304 completed the accepted Service setup.", { exact: true }))
    .toBeVisible();
  const visibleText = await main.innerText();
  expect(visibleText).not.toContain(EXISTING_CLIENT_OPPORTUNITY);
  expect(visibleText).not.toContain(ASSIGNED_OPERATOR.name);
  expect(visibleText).not.toMatch(INTERNAL_IDENTIFIER);
}

async function switchDirectOrganization(page: Page, organizationName: string): Promise<void> {
  await page.goto("/organizations/select");
  await page.getByLabel("Organization").selectOption({ label: organizationName });
  await page.getByRole("button", { name: "Continue" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);
}

async function closeContext(context: BrowserContext | undefined): Promise<void> {
  if (context) await context.close().catch(() => undefined);
}

test.beforeAll(() => {
  const priorProvisionings = runSql(`select pg_catalog.string_agg(
    provisioning.client_organization_id::text, ',' order by provisioning.client_organization_id
  ) from public.managed_client_provisionings provisioning
  where provisioning.actor_user_id='${PROVIDER_OWNER.id}'::uuid
    and provisioning.provisioner_id='${PLATFORM_PROVISIONER_ID}'::uuid
    and provisioning.provider_organization_id='${PROVIDER.id}'::uuid;`);
  if (priorProvisionings) {
    if (priorProvisionings.includes(",")) {
      throw new Error("Controlled-pilot cleanup found ambiguous provisioning lineage.");
    }
    MANAGED_CLIENT.id = priorProvisionings;
    FIXTURE_ORGANIZATION_IDS[1] = priorProvisionings;
    const priorOwnerMembership = runSql(`select coalesce((select id::text
      from public.organization_memberships
      where organization_id='${priorProvisionings}'::uuid
        and user_id='${CLIENT_OWNER.id}'::uuid limit 1),'');`);
    if (priorOwnerMembership) MANAGED_CLIENT.membershipId = priorOwnerMembership;
    cleanupFixture();
  }
  verifyFixtureIdsAreAvailable();
  setupPlatformFixture();
});

test.afterAll(() => {
  cleanupFixture();
});

test("proves one controlled pilot from provisioning through revocation", async ({ browser }) => {
  test.setTimeout(420_000);
  let providerContext: BrowserContext | undefined;
  let unauthorizedContext: BrowserContext | undefined;
  let operatorContext: BrowserContext | undefined;
  let clientOwnerContext: BrowserContext | undefined;

  try {
    providerContext = await browser.newContext();
    const providerPage = await providerContext.newPage();
    await signIn(providerPage, PROVIDER_OWNER.email);

    const providerNavigation = providerPage.getByRole("navigation", { name: "Primary navigation" });
    await expect(providerNavigation.getByRole("link", { name: "Managed Clients" })).toBeVisible();
    await providerNavigation.getByRole("link", { name: "Managed Clients" }).click();
    await expect(providerPage).toHaveURL(/\/managed-clients$/);
    await expect(providerPage.getByRole("heading", { level: 1, name: "Managed Clients" })).toBeVisible();
    await expect(providerPage.getByRole("heading", { name: "Provision a managed Client" }))
      .toBeVisible();
    await providerPage.getByLabel("New Organization name").fill(MANAGED_CLIENT.name);
    await providerPage.getByLabel("Confirmed IANA timezone").fill("America/New_York");
    await providerPage.getByLabel("Initial provider operator").selectOption({
      label: `${PROVIDER_OWNER.name} (owner)`,
    });
    await providerPage.getByLabel("Initial Client Owner email").fill(CLIENT_OWNER.email);
    await providerPage.getByRole("button", { name: "Provision managed Client" }).click();
    await expect(providerPage.getByRole("status")).toContainText(
      `${MANAGED_CLIENT.name} is provisioned. The initial Owner invitation is prepared but no email was sent.`,
    );
    MANAGED_CLIENT.id = runSql(`select id::text from public.organizations
      where name='${MANAGED_CLIENT.name}' and status='active';`);
    FIXTURE_ORGANIZATION_IDS[1] = MANAGED_CLIENT.id;
    expect(MANAGED_CLIENT.id).toMatch(/^[0-9a-f-]{36}$/u);
    expect(runSql(`select pg_catalog.concat_ws('|',timezone,timezone_confirmed::text,
      array_to_string(modules,',')) from public.organizations organization
      join public.managed_client_provisionings provisioning
        on provisioning.client_organization_id=organization.id
      where organization.id='${MANAGED_CLIENT.id}'::uuid;`))
      .toBe("America/New_York|true|atlas_core,client_operations,client_requests,reporting,sales");

    await providerPage.reload();
    await providerPage.locator('select[name="candidateIndex"]').selectOption(
      { label: `${MANAGED_CLIENT.name} / Owner not issued` },
      { timeout: 10_000 },
    );
    await providerPage.getByRole("button", { name: "Issue one-time invitation" }).click();
    await expect(providerPage.getByRole("status")).toContainText("Atlas has not sent an email");
    const invitationUrl = await providerPage.getByLabel("One-time invitation link").inputValue();
    const invitationPath = new URL(invitationUrl).pathname;
    expect(invitationPath).toMatch(/^\/invitations\/aci1_[0-9a-f]{64}$/u);
    expect(await providerPage.locator("body").innerText()).not.toMatch(INTERNAL_IDENTIFIER);

    clientOwnerContext = await browser.newContext();
    const clientOwnerPage = await clientOwnerContext.newPage();
    await clientOwnerPage.goto(invitationPath);
    await clientOwnerPage.getByRole("link", { name: "Sign in securely" }).click();
    await clientOwnerPage.getByLabel("Email").fill(CLIENT_OWNER.email);
    await clientOwnerPage.getByLabel("Password").fill(PASSWORD);
    await clientOwnerPage.getByRole("button", { name: "Sign in" }).click();
    await expect(clientOwnerPage.getByRole("heading", { name: `Join ${MANAGED_CLIENT.name}` }))
      .toBeVisible();
    await clientOwnerPage.getByRole("button", { name: "Accept owner access" }).click();
    await expect(clientOwnerPage).toHaveURL(/\/client-home$/u);
    await expect(clientOwnerPage.getByRole("heading", {
      level: 1,
      name: `Welcome to ${MANAGED_CLIENT.name}`,
    }))
      .toBeVisible();
    await expect(clientOwnerPage.getByRole("region", { name: "New Services" })
      .getByText("No items are currently shown in this section."))
      .toBeVisible();
    MANAGED_CLIENT.membershipId = runSql(`select id::text from public.organization_memberships
      where organization_id='${MANAGED_CLIENT.id}'::uuid
        and user_id='${CLIENT_OWNER.id}'::uuid and role='owner' and status='active';`);
    expect(MANAGED_CLIENT.membershipId).toMatch(/^[0-9a-f-]{36}$/u);

    await providerPage.reload();
    await providerPage.getByLabel("Managed Client and routing owner").selectOption({
      label: `${MANAGED_CLIENT.name} / ${PROVIDER_OWNER.name}`,
    });
    await providerPage.getByLabel("Source label").fill("Controlled pilot Website form");
    await providerPage.getByLabel("External system identity").fill("atlas-sites-studio");
    await providerPage.getByLabel("Sites Studio Site reference").fill("controlled-pilot-site");
    await providerPage.getByLabel("Optional form reference").fill("contact");
    await providerPage.getByLabel("Ed25519 public verification key").fill(sourcePublicKeyBase64);
    await providerPage.getByRole("button", { name: "Configure trusted source" }).click();
    await expect(providerPage.getByRole("status")).toContainText("configured");
    sourceKey = (await providerPage.locator("code").filter({ hasText: /^wli1_/u }).textContent()) ?? "";
    expect(sourceKey).toMatch(/^wli1_[0-9a-f]{64}$/u);

    const signedAt = new Date().toISOString();
    const sourcePayload = {
      schema_version: "atlas.website-lead.v1",
      source_submission_id: SOURCE_SUBMISSION_ID,
      occurred_at: signedAt,
      site_reference: "controlled-pilot-site",
      form_reference: "contact",
      contact_name: "Jordan Referral",
      business_name: LEAD_BUSINESS_NAME,
      email: "jordan.referral@example.test",
      message: "Please follow up about a fictional continuity consultation.",
      contact_permission: "email",
      consent_reference: "controlled-pilot-consent-001",
      source_metadata: { page: "contact" },
    };
    const acceptedIntake = await providerPage.request.post(
      "/api/trusted-intake/website-leads",
      signedPilotSubmission(sourcePayload, signedAt),
    );
    expect(acceptedIntake.status()).toBe(201);
    const acceptedBody = await acceptedIntake.json() as Record<string, string>;
    expect(acceptedBody.receipt).toMatch(/^wlr1_[0-9a-f]{64}$/u);
    const replayedIntake = await providerPage.request.post(
      "/api/trusted-intake/website-leads",
      signedPilotSubmission(sourcePayload, signedAt),
    );
    expect(replayedIntake.status()).toBe(200);
    expect(await replayedIntake.json()).toEqual({ status: "replayed", receipt: acceptedBody.receipt });
    expect(runSql(`select pg_catalog.concat_ws('|',
      (select count(*) from public.trusted_website_lead_intakes where organization_id='${MANAGED_CLIENT.id}'::uuid),
      (select count(*) from public.managed_leads where organization_id='${MANAGED_CLIENT.id}'::uuid),
      (select count(*) from public.client_access_invitations where organization_id='${MANAGED_CLIENT.id}'::uuid and status='accepted'))`))
      .toBe("1|1|1");

    setupFixture();
    await providerPage.reload();
    const grantedScopes = providerPage.getByLabel(`Granted scopes for ${MANAGED_CLIENT.name}`);
    await expect(grantedScopes).toBeVisible();
    await expect(providerPage.getByLabel(`Granted scopes for ${UNRELATED_CLIENT.name}`))
      .toHaveCount(0);
    for (const label of [
      "Client Core", "Sales and Opportunities", "Service Delivery", "Client Requests", "Reporting",
    ]) {
      await expect(grantedScopes.getByText(label, { exact: true })).toBeVisible();
    }
    expect(await providerPage.locator("body").innerText()).not.toMatch(INTERNAL_IDENTIFIER);

    const assignmentForm = providerPage.locator("form").filter({
      has: providerPage.getByRole("button", { name: "Assign operator" }),
    });
    await assignmentForm.getByLabel("Provider operator").selectOption({
      label: `${ASSIGNED_OPERATOR.name} (administrator)`,
    });
    await assignmentForm.getByLabel("Effective client role").selectOption("administrator");
    for (const label of [
      "Client Core", "Sales and Opportunities", "Service Delivery", "Client Requests", "Reporting",
    ]) {
      await assignmentForm.getByLabel(label).check();
    }
    await assignmentForm.getByRole("button", { name: "Assign operator" }).click();
    await expect(providerPage.getByRole("status")).toContainText("Operator access was assigned.");
    const assignment = providerPage.locator("li").filter({ hasText: ASSIGNED_OPERATOR.name });
    await expect(assignment).toContainText("administrator / active");
    for (const label of [
      "Client Core", "Sales and Opportunities", "Service Delivery", "Client Requests", "Reporting",
    ]) {
      await expect(assignment).toContainText(label);
    }

    unauthorizedContext = await browser.newContext();
    const unauthorizedPage = await unauthorizedContext.newPage();
    await signIn(unauthorizedPage, UNAUTHORIZED_OPERATOR.email);
    await expect(unauthorizedPage.getByRole("navigation", { name: "Primary navigation" })
      .getByRole("link", { name: "Managed Clients" })).toHaveCount(0);
    await unauthorizedPage.goto("/organizations/select");
    const unauthorizedSelector = unauthorizedPage.getByLabel("Organization");
    await expect(unauthorizedSelector).toContainText(PROVIDER.name);
    await expect(unauthorizedSelector).not.toContainText(MANAGED_CLIENT.name);
    await expect(unauthorizedSelector).not.toContainText(UNRELATED_CLIENT.name);
    await expectCoarseDenial(unauthorizedPage, "/managed-clients");
    await expectCoarseDenial(unauthorizedPage, "/managed-leads");
    await expectCoarseDenial(unauthorizedPage, "/client-service-reports");
    await unauthorizedPage.goto("/managed-portfolio");
    await expect(unauthorizedPage.getByRole("heading", { name: "Portfolio results are unavailable" }))
      .toBeVisible();
    await expect(unauthorizedPage.getByText(MANAGED_CLIENT.name)).toHaveCount(0);

    operatorContext = await browser.newContext();
    const operatorPage = await operatorContext.newPage();
    await signIn(operatorPage, ASSIGNED_OPERATOR.email);
    await operatorPage.goto("/managed-portfolio");
    await expect(operatorPage.getByRole("heading", { level: 1, name: "Managed Client Portfolio" }))
      .toBeVisible();
    const continuityWorkItems = operatorPage.getByRole("listitem")
      .filter({ hasText: "Complete continuity operations review" })
      .filter({ hasText: MANAGED_CLIENT.clientName });
    await expect(continuityWorkItems).toHaveCount(2);
    const continuityWork = continuityWorkItems.first();
    await expect(continuityWork).toBeVisible();
    await expect(continuityWork.getByText(MANAGED_CLIENT.name, { exact: true })).toBeVisible();
    await expect(continuityWork.getByText(MANAGED_CLIENT.clientName)).toBeVisible();
    await expect(continuityWork.getByText("Complete continuity operations review", { exact: true }))
      .toBeVisible();
    await expect(operatorPage.getByRole("heading", { name: "Waiting on Client" })).toBeVisible();
    await expect(operatorPage.getByRole("heading", { name: "Waiting on External Party" })).toBeVisible();
    await operatorPage.getByLabel("Managed Client").selectOption(MANAGED_CLIENT.name);
    await operatorPage.getByLabel("Urgency").selectOption("overdue");
    await operatorPage.getByRole("button", { name: "Apply filters" }).click();
    await expect(operatorPage).toHaveURL(/managed-portfolio\?client=.*urgency=overdue/u);
    const filteredContinuityWork = operatorPage.getByRole("listitem")
      .filter({ hasText: "Complete continuity operations review" })
      .filter({ hasText: MANAGED_CLIENT.clientName });
    await expect(filteredContinuityWork).toHaveCount(1);
    await filteredContinuityWork.getByRole("button", { name: "Open exact work" }).click();
    await expect(operatorPage).toHaveURL(/\/managed-work\/msp1_[0-9a-f]{64}$/u);
    expect(operatorPage.url()).not.toMatch(/[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}/iu);
    await expect(operatorPage.getByRole("heading", { level: 1, name: "Focused Service Work" }))
      .toBeVisible();
    await expect(operatorPage.getByRole("region", { name: "Selected organization" }))
      .toContainText(MANAGED_CLIENT.name);
    await operatorPage.getByLabel("Resolution note").first()
      .fill("Reviewed and completed through the provider Portfolio.");
    await operatorPage.getByRole("button", { name: "Complete Service work" }).click();
    await expect(operatorPage.getByText("Service work was completed")).toBeVisible();
    await expect(operatorPage.getByRole("button", { name: "Complete Service work" })).toHaveCount(0);
    await operatorPage.getByRole("region", { name: "Selected organization" })
      .getByRole("button", { name: "Return to provider workspace" }).click();
    await expect(operatorPage).toHaveURL(/\/managed-clients$/);
    await operatorPage.goto("/managed-portfolio");
    const recentSection = operatorPage.locator("section").filter({
      has: operatorPage.getByRole("heading", { name: "Recently Completed" }),
    });
    await expect(recentSection.getByText("Complete continuity operations review")).toBeVisible();

    await operatorPage.goto("/organizations/select");
    const operatorSelector = operatorPage.getByLabel("Organization");
    await expect(operatorSelector).toContainText(PROVIDER.name);
    await expect(operatorSelector).toContainText(MANAGED_CLIENT.name);
    await expect(operatorSelector).not.toContainText(UNRELATED_CLIENT.name);
    const operatorChoices = await operatorSelector.locator("option:not([disabled])").evaluateAll(
      (options) => options.map((option) => ({
        label: option.textContent?.trim() ?? "",
        value: (option as HTMLOptionElement).value,
      })),
    );
    expect(operatorChoices).toHaveLength(2);
    expect(operatorChoices.find((choice) => choice.label === PROVIDER.name)?.value)
      .toMatch(/^org1_[0-9a-f]{64}$/u);
    expect(operatorChoices.find((choice) => choice.label === MANAGED_CLIENT.name)?.value)
      .toMatch(/^msp1_[0-9a-f]{64}$/u);
    const selectorMarkup = await operatorPage.content();
    for (const id of [...FIXTURE_USER_IDS, ...FIXTURE_ORGANIZATION_IDS]) {
      expect(selectorMarkup).not.toContain(id);
    }

    await operatorSelector.selectOption({ label: MANAGED_CLIENT.name });
    await operatorPage.getByRole("button", { name: "Continue" }).click();
    await expect(operatorPage).toHaveURL(/\/dashboard$/);
    const selectedOrganization = operatorPage.getByRole("region", { name: "Selected organization" });
    await expect(selectedOrganization).toContainText(MANAGED_CLIENT.name);
    await expect(selectedOrganization).toContainText("Managed client workspace");
    await expect(selectedOrganization)
      .toContainText(`Operating via ${PROVIDER.name} as administrator`);
    await expect(selectedOrganization.getByRole("button", { name: "Return to provider workspace" }))
      .toBeVisible();

    const managedNavigation = operatorPage.getByRole("navigation", { name: "Primary navigation" });
    await expect(managedNavigation.getByRole("link")).toHaveText([
      "Dashboard", "Notifications", "Service Reports", "Managed Leads", "Sales Opportunities",
      "Clients", "Services",
    ]);
    for (const label of [
      "Home", "Campaigns", "Advertisers", "Sales Pipeline", "Artwork", "Payments", "Tasks",
      "Reports", "Managed Clients", "Organization Settings",
    ]) {
      await expect(managedNavigation.getByRole("link", { name: label, exact: true })).toHaveCount(0);
    }

    const reportWindowStart = clientLocalDate(-7);
    const reportWindowEnd = clientLocalDate(0);
    await operatorPage.goto(`/clients/${MANAGED_CLIENT.clientId}`);
    await operatorPage.getByRole("main").getByRole("link", { name: "Service Reports" }).click();
    await expect(operatorPage.getByRole("heading", { level: 1, name: "Client Service Reports" }))
      .toBeVisible();
    await expect(operatorPage.getByText("Build from authoritative delivery evidence"))
      .toBeVisible();
    await operatorPage.getByLabel("Client Service").selectOption({
      label: `${MANAGED_CLIENT.clientName} / ${SERVICE_NAME}`,
    });
    await operatorPage.getByLabel("Window start").fill(reportWindowStart);
    await operatorPage.getByLabel("Window end").fill(reportWindowEnd);
    await operatorPage.getByRole("button", { name: "Preview report" }).click();
    await expect(operatorPage).toHaveURL(/client-service-reports\?service=msp1_[0-9a-f]{64}&start=\d{4}-\d{2}-\d{2}&end=\d{4}-\d{2}-\d{2}$/u);
    await expect(operatorPage.getByRole("heading", { level: 3, name: SERVICE_NAME })).toBeVisible();
    await expect(operatorPage.getByText("This preview is incomplete and cannot be finalized."))
      .toHaveCount(0);
    await operatorPage.getByLabel("Client summary").fill(REPORT_SUMMARY);
    await operatorPage.getByLabel("Priorities for the next period").fill(REPORT_PRIORITIES);
    await operatorPage.getByRole("button", { name: "Finalize immutable report" }).click();
    await expect(operatorPage.getByRole("status")).toContainText("Report finalized.");
    await expect(operatorPage.getByRole("heading", { name: "Finalized Service reports" }))
      .toBeVisible();
    await expect(operatorPage.getByText(REPORT_SUMMARY)).toBeVisible();

    const qualifiedFollowUpOn = clientLocalDate(7);
    await operatorPage.goto("/managed-leads");
    await expect(operatorPage.getByRole("heading", { level: 1, name: "Lead Intake and Follow-Up" }))
      .toBeVisible();
    const salesLaunch = operatorPage.locator("section").filter({
      has: operatorPage.getByRole("heading", { name: "Start with the next true step" }),
    });
    await expect(salesLaunch).toContainText("1 of 7");
    await expect(salesLaunch).toContainText("Record the first contact");
    await expect(salesLaunch).toContainText("Trusted website intake configured");
    await expect(salesLaunch).toContainText("Service Delivery scope active");
    let leadCard = operatorPage.getByRole("listitem").filter({ hasText: LEAD_BUSINESS_NAME });
    await expect(leadCard).toBeVisible();
    await expect(leadCard).toContainText("Controlled pilot Website form");
    await leadCard.getByLabel("Channel").selectOption("email");
    await leadCard.getByLabel("Outcome").selectOption("email_sent");
    await leadCard.getByLabel("Resulting stage").selectOption("follow_up");
    await leadCard.getByLabel("Next follow-up date").fill(clientLocalDate(1));
    await leadCard.getByLabel("Attempt summary")
      .fill("Sent the first-contact introduction and scheduled follow-up.");
    await leadCard.getByRole("button", { name: "Record contact attempt" })
      .evaluate((button: HTMLButtonElement) => button.click());
    await expect.poll(() => runSql(`
      select stage::text || '|' || version::text from public.managed_leads
      where organization_id='${MANAGED_CLIENT.id}'::uuid
        and business_name='${LEAD_BUSINESS_NAME}';
    `)).toBe("follow_up|2");
    await operatorPage.reload();
    await expect(salesLaunch).toContainText("2 of 7");
    await expect(salesLaunch).toContainText("Qualify the first Lead");
    leadCard = operatorPage.getByRole("listitem").filter({ hasText: LEAD_BUSINESS_NAME });
    await expect(leadCard).toContainText("follow up", { ignoreCase: true });

    await leadCard.getByLabel("Channel").selectOption("phone");
    await leadCard.getByLabel("Outcome").selectOption("connected");
    await leadCard.getByLabel("Resulting stage").selectOption("qualified");
    await leadCard.getByLabel("Next follow-up date").fill(qualifiedFollowUpOn);
    await leadCard.getByLabel("Attempt summary")
      .fill("Connected with Jordan and confirmed a qualified continuity consultation.");
    await leadCard.getByRole("button", { name: "Record contact attempt" })
      .evaluate((button: HTMLButtonElement) => button.click());
    await expect.poll(() => runSql(`
      select stage::text || '|' || version::text from public.managed_leads
      where organization_id='${MANAGED_CLIENT.id}'::uuid
        and business_name='${LEAD_BUSINESS_NAME}';
    `)).toBe("qualified|3");
    await operatorPage.reload();
    await expect(salesLaunch).toContainText("3 of 7");
    await expect(salesLaunch).toContainText("Convert the first qualified Lead");
    leadCard = operatorPage.getByRole("listitem").filter({ hasText: LEAD_BUSINESS_NAME });
    await expect(leadCard).toContainText("qualified");

    await expect(leadCard.getByRole("heading", { name: "Convert qualified Lead" })).toBeVisible();
    await leadCard.getByLabel("Opportunity owner").selectOption({ index: 1 });
    await leadCard.getByLabel("Opportunity next action").fill("Prepare a continuity proposal");
    await leadCard.getByLabel("Opportunity due date and time (UTC)").fill("2099-09-01T14:00");
    await leadCard.getByLabel("Estimated value (minor units)").fill("175000");
    await leadCard.getByLabel("Currency").fill("USD");
    await leadCard.getByLabel("Primary Service interest (optional)").selectOption({ label: SERVICE_NAME });
    await leadCard.getByRole("button", { name: "Convert to Opportunity" }).click();
    await expect(leadCard.getByText("Lead converted.", { exact: true })).toBeVisible();
    await expect(leadCard).toContainText("converted");
    await expect(salesLaunch).toContainText("4 of 7");
    await expect(salesLaunch).toContainText("Advance the first Opportunity");
    await expect(leadCard.getByRole("button", { name: "Record contact attempt" })).toHaveCount(0);
    await expect(leadCard.getByRole("link", { name: "Open Sales Opportunities" })).toBeVisible();

    await leadCard.getByRole("link", { name: "Open Sales Opportunities" }).click();
    await expect(operatorPage).toHaveURL(/\/sales-opportunities$/);
    const convertedOpportunity = operatorPage.getByRole("listitem")
      .filter({ hasText: LEAD_BUSINESS_NAME });
    await expect(convertedOpportunity).toContainText("new", { ignoreCase: true });
    await expect(convertedOpportunity).toContainText("Prepare a continuity proposal");
    await expect(convertedOpportunity).toContainText(SERVICE_NAME);
    await expect(convertedOpportunity).toContainText("USD 175000 minor units");
    expect(await operatorPage.locator("body").innerText()).not.toMatch(INTERNAL_IDENTIFIER);
    expect(runSql(`
      select lead.stage::text || '|' ||
        (select count(*) from public.managed_lead_contact_attempts attempt
         where attempt.managed_lead_id=lead.id) || '|' ||
        (select count(*) from public.managed_lead_conversion_events conversion
         where conversion.managed_lead_id=lead.id) || '|' ||
        (select count(*) from public.general_sales_opportunities opportunity
         where opportunity.source_managed_lead_id=lead.id) || '|' ||
        (select count(*) from public.opportunities legacy
         where legacy.organization_id=lead.organization_id)
      from public.managed_leads lead
      where lead.organization_id='${MANAGED_CLIENT.id}'::uuid
        and lead.business_name='${LEAD_BUSINESS_NAME}';
    `)).toBe("converted|2|1|1|0");

    await operatorPage.getByRole("region", { name: "Selected organization" })
      .getByRole("button", { name: "Return to provider workspace" }).click();
    await expect(operatorPage).toHaveURL(/\/managed-clients$/);
    await operatorPage.goto("/managed-portfolio");
    const managedLeadAttention = operatorPage.locator("section").filter({
      has: operatorPage.getByRole("heading", { name: "Managed Lead Attention" }),
    });
    await expect(managedLeadAttention.getByText(LEAD_BUSINESS_NAME)).toHaveCount(0);
    const managedOpportunityAttention = operatorPage.locator("section").filter({
      has: operatorPage.getByRole("heading", { name: "Managed Opportunity Attention" }),
    });
    const managedOpportunity = managedOpportunityAttention.getByRole("listitem")
      .filter({ hasText: LEAD_BUSINESS_NAME });
    await expect(managedOpportunity).toHaveCount(1);
    await expect(managedOpportunity).toContainText("Prepare a continuity proposal");
    await expect(managedOpportunity).toContainText(SERVICE_NAME);
    await expect(managedOpportunity).not.toContainText("175000");
    expect(await managedOpportunity.textContent()).not.toMatch(INTERNAL_IDENTIFIER);
    await managedOpportunity.getByRole("button", { name: "Open Opportunity" }).click();
    await expect(operatorPage).toHaveURL(/\/sales-opportunities\/msp1_[0-9a-f]{64}$/u);
    await expect(operatorPage.getByRole("heading", { level: 1, name: "Focused Opportunity" }))
      .toBeVisible();
    await expect(operatorPage.getByText("Exact converted Lead lineage")).toBeVisible();
    await expect(operatorPage.getByText("USD 175000 minor units")).toBeVisible();
    expect(operatorPage.url()).not.toMatch(/[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}/iu);
    await operatorPage.getByLabel("Next action", { exact: true })
      .fill("Confirm continuity scope");
    await operatorPage.getByLabel("Due date and time (UTC)")
      .fill("2099-09-02T14:00");
    await operatorPage.getByRole("button", { name: "Save Opportunity details" }).click();
    await expect(operatorPage.locator("article").getByText("Confirm continuity scope", { exact: true }))
      .toBeVisible();
    await operatorPage.getByRole("button", { name: "Advance to Qualified" }).click();
    await expect(operatorPage.getByText("Qualified", { exact: true }).first()).toBeVisible();
    await operatorPage.goto("/dashboard");
    const salesAttention = operatorPage.locator("section").filter({
      has: operatorPage.getByRole("heading", { name: "Sales Opportunity Attention" }),
    });
    await expect(salesAttention).toContainText("Confirm continuity scope");
    await expect(salesAttention.getByRole("link", { name: "Open Opportunity" })).toBeVisible();

    await salesAttention.getByRole("link", { name: "Open Opportunity" }).click();
    await expect(operatorPage).toHaveURL(/\/sales-opportunities\/msp1_[0-9a-f]{64}$/u);
    await operatorPage.getByRole("button", { name: "Advance to Proposal" })
      .evaluate((button: HTMLButtonElement) => button.click());
    await expect.poll(() => runSql(`
      select stage::text from public.general_sales_opportunities
      where organization_id='${MANAGED_CLIENT.id}'::uuid
        and title='${LEAD_BUSINESS_NAME}';
    `)).toBe("proposal");
    await operatorPage.reload();
    await expect(operatorPage.getByText("Proposal", { exact: true }).first()).toBeVisible();
    await operatorPage.getByRole("button", { name: "Advance to Decision" })
      .evaluate((button: HTMLButtonElement) => button.click());
    await expect.poll(() => runSql(`
      select stage::text from public.general_sales_opportunities
      where organization_id='${MANAGED_CLIENT.id}'::uuid
        and title='${LEAD_BUSINESS_NAME}';
    `)).toBe("decision");
    await operatorPage.reload();
    await expect(operatorPage.getByText("Decision", { exact: true }).first()).toBeVisible();
    await expect(operatorPage.getByText("A similar customer may already exist.", { exact: false }))
      .toBeVisible();
    const separateClientForm = operatorPage
      .getByRole("heading", { name: "Create a separate customer" }).locator("..");
    await separateClientForm.getByLabel("Customer name").fill(NEW_CLIENT_NAME);
    await separateClientForm.getByLabel(
      "I reviewed the possible match and intend to create a separate customer.",
    ).check();
    await separateClientForm.getByRole("button", { name: "Create customer and mark Won" })
      .evaluate((button: HTMLButtonElement) => button.click());
    await expect.poll(() => runSql(`
      select stage::text from public.general_sales_opportunities
      where organization_id='${MANAGED_CLIENT.id}'::uuid
        and title='${LEAD_BUSINESS_NAME}';
    `)).toBe("won");
    await operatorPage.reload();
    await expect(operatorPage.getByText("Won", { exact: true }).first()).toBeVisible();
    await expect(operatorPage.getByText("Won Client Linked", { exact: true })).toBeVisible();
    await expect(operatorPage.getByRole("heading", {
      name: "Confirm what was sold before operational work begins.",
    })).toBeVisible();
    await expect(operatorPage.getByText(
      "Service interests are suggestions only.",
      { exact: false },
    )).toBeVisible();
    const convertedOpportunityUrl = operatorPage.url();
    await operatorPage.goto("/managed-leads");
    await expect(salesLaunch).toContainText("5 of 7");
    await expect(salesLaunch).toContainText("Record the first onboarding decision");
    await operatorPage.goto(convertedOpportunityUrl);
    await operatorPage.getByRole("checkbox", { name: new RegExp(SERVICE_NAME) }).check();
    await useNextOperationId(operatorPage, SOLD_SERVICES_DECISION_OPERATION_ID);
    await operatorPage.getByRole("button", { name: "Record sold Services" })
      .evaluate((button: HTMLButtonElement) => button.click());
    await expect.poll(() => runSql(`
      select decision.outcome::text || '|' || decision.sold_service_count::text
      from public.won_sale_onboarding_decisions as decision
      join public.general_sales_opportunities as opportunity
        on opportunity.organization_id=decision.organization_id
        and opportunity.id=decision.opportunity_id
      where decision.organization_id='${MANAGED_CLIENT.id}'::uuid
        and opportunity.title='${LEAD_BUSINESS_NAME}';
    `)).toBe("services_confirmed|1");
    await operatorPage.goto("/managed-leads");
    await expect(salesLaunch).toContainText("6 of 7");
    await expect(salesLaunch).toContainText("Complete the first Service handoff");
    await operatorPage.goto(convertedOpportunityUrl);
    await operatorPage.reload();
    await expect(operatorPage.getByRole("heading", { name: SERVICE_NAME })).toBeVisible();
    await expect(operatorPage.getByText("Continuity Handoff Standard", { exact: false }))
      .toBeVisible();
    await operatorPage.getByLabel("Primary Service owner")
      .selectOption({ label: `${CLIENT_OWNER.name} (owner)` });
    const handoffDueOn = runSql(`
      select public.client_service_effective_date(
        '${MANAGED_CLIENT.id}'::uuid, pg_catalog.statement_timestamp()
      ) + 7;
    `);
    await operatorPage.getByLabel("First delivery due date").fill(handoffDueOn);
    await useNextOperationId(operatorPage, SERVICE_HANDOFF_OPERATION_ID);
    await operatorPage.getByRole("button", { name: "Start Service delivery" })
      .evaluate((button: HTMLButtonElement) => button.click());
    await expect.poll(() => runSql(`
      select count(*)
      from public.won_sale_service_handoffs as handoff
      join public.general_sales_opportunities as opportunity
        on opportunity.organization_id=handoff.organization_id
        and opportunity.id=handoff.opportunity_id
      where handoff.organization_id='${MANAGED_CLIENT.id}'::uuid
        and opportunity.title='${LEAD_BUSINESS_NAME}';
    `)).toBe("1");
    await operatorPage.reload();
    await expect(operatorPage.getByText("Handoff complete")).toBeVisible();
    expect(await operatorPage.locator("body").innerText()).not.toMatch(INTERNAL_IDENTIFIER);
    await operatorPage.goto("/managed-leads");
    await expect(salesLaunch).toContainText("7 of 7");
    await expect(salesLaunch).toContainText("Managed Sales is in motion");
    await expect(salesLaunch.getByText("Open Opportunity")).toHaveCount(0);

    expect(runSql(`
      select lead.stage::text || '|' ||
        (select count(*) from public.managed_lead_contact_attempts attempt
         where attempt.managed_lead_id=lead.id) || '|' ||
        opportunity.stage::text || '|' || linkage.resolution || '|' ||
        linkage.client_created::text || '|' ||
        linkage.create_separate_confirmed::text || '|' ||
        linkage.duplicate_candidate_count::text || '|' || client.name
      from public.managed_leads lead
      join public.general_sales_opportunities opportunity
        on opportunity.source_managed_lead_id=lead.id
      join public.general_sales_won_client_linkages linkage
        on linkage.organization_id=opportunity.organization_id
        and linkage.opportunity_id=opportunity.id
      join public.clients client
        on client.organization_id=linkage.organization_id and client.id=linkage.client_id
      where lead.organization_id='${MANAGED_CLIENT.id}'::uuid
        and lead.business_name='${LEAD_BUSINESS_NAME}';
    `)).toBe(`converted|2|won|new_client|true|true|1|${NEW_CLIENT_NAME}`);
    expect(runSql(`
      select decision.outcome::text || '|' || decision.sold_service_count::text || '|' ||
        (select count(*) from public.won_sale_service_handoffs as handoff
         where handoff.decision_id=decision.id) || '|' ||
        (select count(*) from public.service_delivery_playbook_applications as application
         where application.playbook_version_id='${HANDOFF_PLAYBOOK_VERSION_ID}'::uuid)
      from public.won_sale_onboarding_decisions as decision
      join public.general_sales_opportunities as opportunity
        on opportunity.organization_id=decision.organization_id
        and opportunity.id=decision.opportunity_id
      where decision.organization_id='${MANAGED_CLIENT.id}'::uuid
        and opportunity.title='${LEAD_BUSINESS_NAME}';
    `)).toBe("services_confirmed|1|1|1");

    await operatorPage.goto("/client-service-reports");
    await operatorPage.getByLabel("Client Service").selectOption({
      label: `${NEW_CLIENT_NAME} / ${SERVICE_NAME}`,
    });
    await operatorPage.getByLabel("Window start").fill(reportWindowStart);
    await operatorPage.getByLabel("Window end").fill(reportWindowEnd);
    await operatorPage.getByRole("button", { name: "Preview report" }).click();
    await expect(operatorPage).toHaveURL(
      /client-service-reports\?service=msp1_[0-9a-f]{64}&start=\d{4}-\d{2}-\d{2}&end=\d{4}-\d{2}-\d{2}$/u,
    );
    const reportBuilder = operatorPage.getByRole("button", { name: "Preview report" })
      .locator("xpath=ancestor::section[1]");
    const salesActivity = reportBuilder
      .getByRole("heading", { name: "Sales activity", exact: true }).locator("..");
    const onboardingEvidence = reportBuilder
      .getByRole("heading", { name: "Service onboarding", exact: true }).locator("..");
    for (const label of [
      "Leads received", "First contacts completed", "Follow-ups completed",
      "Leads qualified", "Leads converted", "Opportunities created", "Opportunities won",
    ]) {
      await expect(salesActivity.getByText(label, { exact: true }).locator("..")
        .getByText("1", { exact: true }))
        .toBeVisible();
    }
    for (const label of ["Awaiting first contact", "Overdue first contacts", "Overdue follow-ups",
      "Leads disqualified", "Open opportunities", "Opportunities lost",
      "Overdue Sales next actions"]) {
      await expect(salesActivity.getByText(label, { exact: true }).locator("..")
        .getByText("0", { exact: true }))
        .toBeVisible();
    }
    await expect(onboardingEvidence.getByText("Sold Services confirmed", { exact: true }).locator("..")
      .getByText("1", { exact: true })).toBeVisible();
    await expect(onboardingEvidence.getByText("Service handoffs completed", { exact: true }).locator("..")
      .getByText("1", { exact: true })).toBeVisible();
    await expect(onboardingEvidence.getByText("Service handoffs pending", { exact: true }).locator("..")
      .getByText("0", { exact: true })).toBeVisible();
    const reportText = await operatorPage.getByRole("main").innerText();
    expect(reportText).not.toMatch(
      /generated revenue|collected revenue|return on investment|\bROI\b|cost per lead|website conversion rate|guaranteed sales impact/iu,
    );
    expect(reportText).not.toMatch(INTERNAL_IDENTIFIER);
    await operatorPage.getByLabel("Client summary").fill(SALES_REPORT_SUMMARY);
    await operatorPage.getByLabel("Priorities for the next period").fill(SALES_REPORT_PRIORITIES);
    await operatorPage.getByRole("button", { name: "Finalize immutable report" }).click();
    await expect(operatorPage.getByRole("status")).toContainText("Report finalized.");
    await expect(operatorPage.getByText(SALES_REPORT_SUMMARY)).toBeVisible();
    const salesReportPreviewPath = new URL(operatorPage.url()).pathname
      + new URL(operatorPage.url()).search;

    setAssignedOperatorScopes([
      "client_core", "service_delivery", "client_requests", "reporting",
    ]);
    await operatorPage.goto(salesReportPreviewPath);
    await expect(reportBuilder.getByText(
      "Sales activity is not included because this report has no applicable Sales source.",
    )).toBeVisible();
    await expect(reportBuilder.getByText("Leads received")).toHaveCount(0);
    await expect(reportBuilder.getByRole("button", { name: "Finalize immutable report" }))
      .toBeVisible();

    setAssignedOperatorScopes([
      "client_core", "sales", "client_requests", "reporting",
    ]);
    await operatorPage.goto(salesReportPreviewPath);
    await expect(reportBuilder.getByText(
      "Service onboarding evidence is incomplete because Service Delivery access is not available.",
    )).toBeVisible();
    await expect(reportBuilder.getByText("This preview is incomplete and cannot be finalized."))
      .toBeVisible();
    await expect(reportBuilder.getByRole("button", { name: "Finalize immutable report" }))
      .toHaveCount(0);

    setAssignedOperatorScopes([
      "client_core", "sales", "service_delivery", "client_requests", "reporting",
    ]);
    await operatorPage.goto("/sales-opportunities");
    const createOpportunityForm = operatorPage
      .getByRole("heading", { name: "Create an Opportunity" }).locator("..");
    await createOpportunityForm.getByLabel("Opportunity title")
      .fill(EXISTING_CLIENT_OPPORTUNITY);
    await createOpportunityForm.getByLabel("Prospect name (required without Client)")
      .fill("Juniper Existing Prospect");
    await createOpportunityForm.getByLabel("Sales owner").selectOption({ index: 1 });
    await createOpportunityForm.getByLabel("Next action")
      .fill("Qualify the existing customer relationship");
    await createOpportunityForm.getByLabel("Due date and time (UTC)")
      .fill("2099-09-03T14:00");
    await createOpportunityForm.getByRole("button", { name: "Create Opportunity" }).click();
    await expect(createOpportunityForm.getByRole("status")).toHaveText("Opportunity saved.");
    let existingClientOpportunity = operatorPage.getByRole("listitem")
      .filter({ hasText: EXISTING_CLIENT_OPPORTUNITY });
    for (const [stage, nextAction] of [
      ["qualified", "Confirm existing customer scope"],
      ["proposal", "Present existing customer proposal"],
      ["decision", "Confirm existing customer decision"],
    ] as const) {
      await existingClientOpportunity.getByLabel("Stage").selectOption(stage);
      await existingClientOpportunity.getByLabel("Owner").selectOption({ index: 1 });
      await existingClientOpportunity.getByLabel("Next action").fill(nextAction);
      await existingClientOpportunity.getByLabel("Due date and time (UTC)")
        .fill("2099-09-04T14:00");
      await existingClientOpportunity.getByRole("button", { name: "Advance Opportunity" })
        .evaluate((button: HTMLButtonElement) => button.click());
      await expect.poll(() => runSql(`
        select stage::text from public.general_sales_opportunities
        where organization_id='${MANAGED_CLIENT.id}'::uuid
          and title='${EXISTING_CLIENT_OPPORTUNITY}';
      `)).toBe(stage);
      await operatorPage.reload();
      existingClientOpportunity = operatorPage.getByRole("listitem")
        .filter({ hasText: EXISTING_CLIENT_OPPORTUNITY });
    }
    await existingClientOpportunity
      .getByRole("link", { name: "Review customer and complete sale" }).click();
    const existingClientForm = operatorPage
      .getByRole("heading", { name: "Use an existing customer" }).locator("..");
    await existingClientForm.getByLabel("Customer")
      .selectOption({ label: MANAGED_CLIENT.clientName });
    await existingClientForm.getByRole("button", { name: "Use this customer and mark Won" })
      .evaluate((button: HTMLButtonElement) => button.click());
    await expect.poll(() => runSql(`
      select stage::text from public.general_sales_opportunities
      where organization_id='${MANAGED_CLIENT.id}'::uuid
        and title='${EXISTING_CLIENT_OPPORTUNITY}';
    `)).toBe("won");
    await operatorPage.reload();
    await expect(operatorPage.getByText("Won", { exact: true }).first()).toBeVisible();
    await useNextOperationId(operatorPage, NO_ONBOARDING_DECISION_OPERATION_ID);
    await operatorPage.getByRole("button", { name: "Confirm no onboarding" })
      .evaluate((button: HTMLButtonElement) => button.click());
    await expect.poll(() => runSql(`
      select decision.outcome::text
      from public.won_sale_onboarding_decisions as decision
      join public.general_sales_opportunities as opportunity
        on opportunity.organization_id=decision.organization_id
        and opportunity.id=decision.opportunity_id
      where decision.organization_id='${MANAGED_CLIENT.id}'::uuid
        and opportunity.title='${EXISTING_CLIENT_OPPORTUNITY}';
    `)).toBe("no_onboarding");
    await operatorPage.reload();
    await expect(operatorPage.getByText("No Service onboarding required")).toBeVisible();
    await expect(operatorPage.getByText(
      "no remaining Service handoff attention",
      { exact: false },
    )).toBeVisible();
    expect(await operatorPage.locator("body").innerText()).not.toMatch(INTERNAL_IDENTIFIER);

    expect(runSql(`
      select opportunity.stage::text || '|' || linkage.resolution || '|' ||
        linkage.client_created::text || '|' || client.name || '|' ||
        (opportunity.source_managed_lead_id is null)::text
      from public.general_sales_opportunities opportunity
      join public.general_sales_won_client_linkages linkage
        on linkage.organization_id=opportunity.organization_id
        and linkage.opportunity_id=opportunity.id
      join public.clients client
        on client.organization_id=linkage.organization_id and client.id=linkage.client_id
      where opportunity.organization_id='${MANAGED_CLIENT.id}'::uuid
        and opportunity.title='${EXISTING_CLIENT_OPPORTUNITY}';
    `)).toBe(`won|existing_client|false|${MANAGED_CLIENT.clientName}|true`);
    expect(runSql(`
      select count(*) || '|' ||
        count(*) filter (where resolution='new_client') || '|' ||
        count(*) filter (where resolution='existing_client')
      from public.general_sales_won_client_linkages
      where organization_id='${MANAGED_CLIENT.id}'::uuid;
    `)).toBe("2|1|1");
    expect(runSql(`
      select
        (select count(*) from public.client_services
         where organization_id='${MANAGED_CLIENT.id}'::uuid) || '|' ||
        (select count(*) from public.service_obligations
         where organization_id='${MANAGED_CLIENT.id}'::uuid) || '|' ||
        (select count(*) from public.service_obligation_occurrences
         where organization_id='${MANAGED_CLIENT.id}'::uuid) || '|' ||
        (select count(*) from public.opportunities
         where organization_id='${MANAGED_CLIENT.id}'::uuid) || '|' ||
        (select count(*) from public.campaigns
         where organization_id='${MANAGED_CLIENT.id}'::uuid) || '|' ||
        (select count(*) from public.artwork_assets
         where organization_id='${MANAGED_CLIENT.id}'::uuid) || '|' ||
        (select count(*) from public.payment_receipts
         where organization_id='${MANAGED_CLIENT.id}'::uuid) || '|' ||
        (select count(*) from public.campaign_production_packages
         where organization_id='${MANAGED_CLIENT.id}'::uuid);
    `)).toBe("2|2|1|0|0|0|0|0");
    expect(runSql(`
      select enabled::text from public.organization_direct_mail_entitlements
      where organization_id='${MANAGED_CLIENT.id}'::uuid;
    `)).toBe("false");

    await operatorPage.goto("/clients");
    await expect(operatorPage.getByRole("heading", { level: 1, name: "Clients" })).toBeVisible();
    await expect(operatorPage.getByText(MANAGED_CLIENT.clientName)).toBeVisible();
    await expect(operatorPage.getByText(UNRELATED_CLIENT.clientName)).toHaveCount(0);
    await operatorPage.getByRole("link", { name: `Open ${MANAGED_CLIENT.clientName}` }).click();
    await expect(operatorPage.getByRole("heading", { level: 1, name: MANAGED_CLIENT.clientName }))
      .toBeVisible();
    await expect(operatorPage.getByRole("region", { name: "Client 360" })).toBeVisible();
    await expect(operatorPage.getByRole("heading", { name: "Contacts" })).toBeVisible();
    await expect(operatorPage.getByRole("heading", { name: "Locations" })).toBeVisible();
    await expect(operatorPage.getByRole("heading", { name: "Services" })).toBeVisible();

    await operatorPage.goto("/services");
    await expect(operatorPage.getByRole("heading", { level: 1, name: "Service Catalog" })).toBeVisible();
    await expect(operatorPage.getByText(SERVICE_NAME)).toBeVisible();

    await expectCoarseDenial(operatorPage, `/clients/${UNRELATED_CLIENT.clientId}`);
    await expectCoarseDenial(operatorPage, `/clients/${FORGED_CLIENT_ID}`);
    for (const path of [
      "/campaigns", "/payments", "/tasks", "/organizations/settings", "/managed-clients",
    ]) {
      await expectCoarseDenial(operatorPage, path);
    }

    await clientOwnerPage.goto("/client-home");
    await clientOwnerPage.setViewportSize({ width: 390, height: 844 });
    await clientOwnerPage.goto("/client-home");
    await expect(clientOwnerPage.getByRole("heading", {
      level: 1, name: `Welcome to ${MANAGED_CLIENT.name}`,
    })).toBeVisible();
    await expect(clientOwnerPage.getByRole("heading", { name: "What 304 is working on" }))
      .toBeVisible();
    await expect(clientOwnerPage.getByRole("heading", { name: "Latest Service report" }))
      .toBeVisible();
    await expect(clientOwnerPage.getByText(SALES_REPORT_SUMMARY)).toBeVisible();
    await expect(clientOwnerPage.getByText(SALES_REPORT_PRIORITIES)).toBeVisible();
    await expectClientHomeSalesAndOnboarding(clientOwnerPage);
    await expect(clientOwnerPage.getByText(LEAD_BUSINESS_NAME)).toHaveCount(0);
    await expect(clientOwnerPage.getByText(ASSIGNED_OPERATOR.name)).toHaveCount(0);
    const clientHomeViewport = await clientOwnerPage.evaluate(() => ({
      clientWidth: document.documentElement.clientWidth,
      scrollWidth: document.documentElement.scrollWidth,
    }));
    expect(clientHomeViewport.scrollWidth).toBeLessThanOrEqual(clientHomeViewport.clientWidth);

    const focusedReportLink = clientOwnerPage.getByRole("link", {
      name: "Open finalized report",
    });
    const focusedReportPath = await focusedReportLink.getAttribute("href");
    expect(focusedReportPath).toMatch(
      /^\/client-service-reports\?report=msp1_[0-9a-f]{64}$/u,
    );
    await focusedReportLink.click();
    await expect(clientOwnerPage.getByText(SALES_REPORT_SUMMARY)).toBeVisible();
    await expect(clientOwnerPage.getByText(SALES_REPORT_PRIORITIES)).toBeVisible();
    await expect(clientOwnerPage.getByText("Build from authoritative delivery evidence"))
      .toHaveCount(0);
    await clientOwnerPage.emulateMedia({ media: "print" });
    await expect(clientOwnerPage.getByText(SALES_REPORT_SUMMARY)).toBeVisible();
    await clientOwnerPage.emulateMedia({ media: "screen" });
    await clientOwnerPage.setViewportSize({ width: 1280, height: 900 });

    await clientOwnerPage.goto("/client-home");
    await expectClientHomeSalesAndOnboarding(clientOwnerPage);
    await clientOwnerPage.getByRole("link", { name: "View report history" }).click();
    await expect(clientOwnerPage).toHaveURL(/\/client-service-reports$/u);
    await expect(clientOwnerPage.getByText(REPORT_SUMMARY)).toBeVisible();
    await expect(clientOwnerPage.getByText(SALES_REPORT_SUMMARY)).toBeVisible();
    await clientOwnerPage.goto(`/clients/${MANAGED_CLIENT.clientId}`);
    await clientOwnerPage.getByRole("main")
      .getByRole("link", { name: "Service Reports" }).click();
    await expect(clientOwnerPage.getByText(REPORT_SUMMARY)).toBeVisible();
    await expect(clientOwnerPage.getByText(SALES_REPORT_SUMMARY)).toBeVisible();

    await providerPage.goto("/managed-clients");
    await expect(providerPage.getByText("Local pilot ready", { exact: true })).toBeVisible();
    await expect(providerPage.getByText(
      "Hosted preview not established / Production configuration incomplete",
      { exact: true },
    )).toBeVisible();
    const changedReplay = await providerPage.request.post(
      "/api/trusted-intake/website-leads",
      signedPilotSubmission({
        ...sourcePayload,
        message: "Changed fictional controlled-pilot message.",
      }, signedAt),
    );
    expect(changedReplay.status()).toBe(409);
    expect(JSON.stringify(await changedReplay.json()))
      .not.toContain("Changed fictional controlled-pilot message.");

    await clientOwnerPage.goto("/managed-clients");
    await expect(clientOwnerPage.getByText(PROVIDER.name)).toBeVisible();
    await expect(clientOwnerPage.getByText(UNRELATED_CLIENT.name)).toHaveCount(0);

    await switchDirectOrganization(clientOwnerPage, UNRELATED_CLIENT.name);
    await expectCoarseDenial(clientOwnerPage, focusedReportPath!);
    await clientOwnerPage.goto("/client-service-reports");
    await expect(clientOwnerPage.getByText(REPORT_SUMMARY)).toHaveCount(0);
    await expect(clientOwnerPage.getByText(SALES_REPORT_SUMMARY)).toHaveCount(0);
    await expect(clientOwnerPage.getByText("No finalized Service reports are available."))
      .toBeVisible();
    await expectCoarseDenial(clientOwnerPage, "/managed-leads");
    await clientOwnerPage.goto("/managed-clients");
    await expect(clientOwnerPage.getByRole("heading", { name: "No managed-service relationships" }))
      .toBeVisible();
    await expect(clientOwnerPage.getByText(PROVIDER.name)).toHaveCount(0);
    await expect(clientOwnerPage.getByText(MANAGED_CLIENT.name)).toHaveCount(0);

    await switchDirectOrganization(clientOwnerPage, MANAGED_CLIENT.name);
    await clientOwnerPage.goto("/managed-clients");
    const clientRelationship = clientOwnerPage.locator("article").filter({ hasText: PROVIDER.name });
    await expect(clientRelationship).toContainText("active");
    await clientRelationship.getByRole("button", { name: "Revoke managed access" }).click();
    await expect(clientRelationship).toContainText("revoked");
    await expect(clientRelationship.getByRole("button", { name: "Revoke managed access" }))
      .toHaveCount(0);

    await operatorPage.goto("/client-service-reports");
    await expect(operatorPage).toHaveURL(/\/organizations\/select$/);
    await operatorPage.goto("/clients");
    await expect(operatorPage).toHaveURL(/\/organizations\/select$/);
    const staleSelector = operatorPage.getByLabel("Organization");
    await expect(staleSelector).toContainText(PROVIDER.name);
    await expect(staleSelector).not.toContainText(MANAGED_CLIENT.name);
    await expect(staleSelector).not.toContainText(UNRELATED_CLIENT.name);
    await staleSelector.selectOption({ label: PROVIDER.name });
    await operatorPage.getByRole("button", { name: "Continue" }).click();
    await expect(operatorPage).toHaveURL(/\/dashboard$/);

    await providerPage.reload();
    const historicalRelationship = providerPage.locator("article")
      .filter({ hasText: MANAGED_CLIENT.name });
    await expect(historicalRelationship).toContainText("revoked");
    await expect(historicalRelationship).toContainText(ASSIGNED_OPERATOR.name);
    await expect(historicalRelationship).toContainText("administrator / revoked");
    await expect(historicalRelationship.getByRole("button", { name: "Assign operator" }))
      .toHaveCount(0);
    await expect(historicalRelationship.getByRole("button", { name: "Revoke operator" }))
      .toHaveCount(0);
  } finally {
    await closeContext(clientOwnerContext);
    await closeContext(operatorContext);
    await closeContext(unauthorizedContext);
    await closeContext(providerContext);
  }
});

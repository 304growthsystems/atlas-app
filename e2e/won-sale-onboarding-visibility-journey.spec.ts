import { spawnSync } from "node:child_process";

import { expect, test, type Page } from "@playwright/test";

const OWNER = { id: "fc900000-0000-4000-8000-000000000000", email: "won-sale-visibility-owner@atlas-local.test", name: "Fictional Visibility Owner" };
const CLIENT_OWNER = { id: "fc900000-0000-4000-8000-000000000011", email: "won-sale-client-owner@atlas-local.test", name: "Fictional Client Owner" };
const CLIENT_OWNER_MEMBERSHIP_ID = "fc900000-0000-4000-8000-000000000012";
const PASSWORD = "AtlasVisibilityLocal!2026";
const PROVIDER = { id: "fc800000-0000-4000-8000-000000000001", name: "Fictional Visibility Provider" };
const PROVIDER_MEMBERSHIP_ID = "fc800000-0000-4000-8000-000000000002";
const PROVISION_OPERATION_ID = "fc800000-0000-4000-8000-000000000003";
const ASSIGN_OPERATION_ID = "fc800000-0000-4000-8000-000000000004";
const ORGANIZATION = { id: "fc900000-0000-4000-8000-000000000001", name: "Atlas Won Sale Visibility Lab" };
const MEMBERSHIP_ID = "fc900000-0000-4000-8000-000000000002";
const CLIENT = { id: "fc900000-0000-4000-8000-000000000003", name: "Fictional Northstar Clinic" };
const FRESH_SERVICE = { id: "fc900000-0000-4000-8000-000000000004", code: "visibility_launch", name: "Visibility Launch Service" };
const EXISTING_SERVICE = { id: "fc900000-0000-4000-8000-000000000005", code: "visibility_existing", name: "Existing Visibility Service" };
const CLIENT_SERVICE_ID = "fc900000-0000-4000-8000-000000000006";
const EXISTING_OBLIGATION_ID = "fc900000-0000-4000-8000-000000000007";
const PLAYBOOK_ID = "fc900000-0000-4000-8000-000000000008";
const PLAYBOOK_VERSION_ID = "fc900000-0000-4000-8000-000000000009";
const TEMPLATE_ID = "fc900000-0000-4000-8000-000000000010";
const EXISTING_PLAYBOOK_ID = "fc900000-0000-4000-8000-000000000013";
const EXISTING_PLAYBOOK_VERSION_ID = "fc900000-0000-4000-8000-000000000014";
const TITLES = {
  activation: "Fictional Guided Activation Sale",
  noOnboarding: "Fictional No Onboarding Sale",
  partial: "Fictional Partial Handoff Sale",
  existing: "Fictional Existing Service Sale",
};
const OPPORTUNITIES = [
  ["fc910000-0000-4000-8000-000000000001", "fc920000-0000-4000-8000-000000000001", "fc930000-0000-4000-8000-000000000001", TITLES.activation],
  ["fc910000-0000-4000-8000-000000000002", "fc920000-0000-4000-8000-000000000002", "fc930000-0000-4000-8000-000000000002", TITLES.noOnboarding],
  ["fc910000-0000-4000-8000-000000000003", "fc920000-0000-4000-8000-000000000003", "fc930000-0000-4000-8000-000000000003", TITLES.partial],
  ["fc910000-0000-4000-8000-000000000004", "fc920000-0000-4000-8000-000000000004", "fc930000-0000-4000-8000-000000000004", TITLES.existing],
] as const;
const PARTIAL_DECISION_ID = "fc940000-0000-4000-8000-000000000001";
const PARTIAL_LINK_ID = "fc950000-0000-4000-8000-000000000001";
const PARTIAL_LINK_EVENT_ID = "fc960000-0000-4000-8000-000000000001";
const INTERNAL_IDENTIFIER = /(?:msp1_|org1_|[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}|operation_id|assignment_id|relationship_id)/iu;

function runSql(sql: string): string {
  for (let attempt = 0; attempt < 40; attempt += 1) {
    const result = spawnSync("docker", ["exec", "-i",
      process.env.ATLAS_DB_CONTAINER ?? "supabase_db_atlas-app", "psql",
      "-U", "postgres", "-d", "postgres", "-v", "ON_ERROR_STOP=1", "-Atq"],
    { input: sql, encoding: "utf8", windowsHide: true });
    if (result.status === 0) return result.stdout.trim();
    const detail = result.stderr || result.stdout;
    if (!/(?:No such container|No such file or directory|server closed the connection unexpectedly)/u.test(detail)) {
      throw new Error(`Won-sale visibility fixture failed: ${detail}`);
    }
    Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 250);
  }
  throw new Error("Won-sale visibility fixture failed: local PostgreSQL did not become ready.");
}

function cleanupFixture(): void {
  runSql(`begin; set local session_replication_role=replica;
    update public.profiles set active_organization_id=null,
      active_managed_service_assignment_id=null where id='${OWNER.id}'::uuid;
    delete from public.managed_service_control_operations where actor_user_id='${OWNER.id}'::uuid;
    delete from public.managed_service_events where actor_user_id='${OWNER.id}'::uuid
      or provider_organization_id='${PROVIDER.id}'::uuid
      or client_organization_id='${ORGANIZATION.id}'::uuid;
    delete from public.managed_service_operator_assignments
      where provider_organization_id='${PROVIDER.id}'::uuid
        and client_organization_id='${ORGANIZATION.id}'::uuid;
    delete from public.managed_service_relationships
      where provider_organization_id='${PROVIDER.id}'::uuid
        and client_organization_id='${ORGANIZATION.id}'::uuid;
    do $cleanup$ declare item record; begin for item in
      select table_schema,table_name from information_schema.columns
      where table_schema='public' and column_name='organization_id'
    loop execute pg_catalog.format(
      'delete from %I.%I where organization_id in (''${PROVIDER.id}''::uuid,''${ORGANIZATION.id}''::uuid)',
      item.table_schema,item.table_name); end loop; end $cleanup$;
    delete from public.profiles where id='${OWNER.id}'::uuid;
    delete from public.profiles where id='${CLIENT_OWNER.id}'::uuid;
    delete from auth.identities where user_id='${OWNER.id}'::uuid;
    delete from auth.identities where user_id='${CLIENT_OWNER.id}'::uuid;
    delete from auth.users where id='${OWNER.id}'::uuid;
    delete from auth.users where id='${CLIENT_OWNER.id}'::uuid;
    delete from public.organizations where id in ('${PROVIDER.id}'::uuid,'${ORGANIZATION.id}'::uuid);
    commit;
    do $verify$ declare item record; residue bigint; begin for item in
      select table_schema,table_name from information_schema.columns
      where table_schema='public' and column_name='organization_id'
    loop execute pg_catalog.format(
      'select count(*) from %I.%I where organization_id in (''${PROVIDER.id}''::uuid,''${ORGANIZATION.id}''::uuid)',
      item.table_schema,item.table_name) into residue;
      if residue<>0 then raise exception 'WON_SALE_VISIBILITY_RESIDUE in %.%',item.table_schema,item.table_name; end if;
    end loop; if exists(select 1 from auth.users where id in ('${OWNER.id}'::uuid,'${CLIENT_OWNER.id}'::uuid))
      or exists(select 1 from public.organizations where id in ('${PROVIDER.id}'::uuid,'${ORGANIZATION.id}'::uuid))
      or exists(select 1 from public.managed_service_relationships
        where provider_organization_id='${PROVIDER.id}'::uuid or client_organization_id='${ORGANIZATION.id}'::uuid)
      then raise exception 'WON_SALE_VISIBILITY_AUTH_RESIDUE'; end if; end $verify$;`);
}

function setupFixture(): void {
  cleanupFixture();
  const opportunityValues = OPPORTUNITIES.map(([id, , , title]) =>
    `('${id}'::uuid,'${ORGANIZATION.id}'::uuid,'${title}','manual','${CLIENT.id}'::uuid,'${MEMBERSHIP_ID}'::uuid,'${MEMBERSHIP_ID}'::uuid,'won',1)`).join(",");
  const eventValues = OPPORTUNITIES.map(([id, eventId]) =>
    `('${eventId}'::uuid,'${ORGANIZATION.id}'::uuid,'${id}'::uuid,'${OWNER.id}'::uuid,'${MEMBERSHIP_ID}'::uuid,'updated','won','${OWNER.name}',1)`).join(",");
  const linkageValues = OPPORTUNITIES.map(([id, eventId, linkageId]) =>
    `('${linkageId}'::uuid,'${ORGANIZATION.id}'::uuid,'${id}'::uuid,'${CLIENT.id}'::uuid,'${OWNER.id}'::uuid,'${MEMBERSHIP_ID}'::uuid,'existing_client',0,false,false,'${eventId}'::uuid)`).join(",");
  runSql(`begin;
    insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,
      confirmation_token,recovery_token,email_change_token_new,email_change,raw_app_meta_data,
      raw_user_meta_data,created_at,updated_at) values ('${OWNER.id}'::uuid,
      '00000000-0000-0000-0000-000000000000'::uuid,'authenticated','authenticated',
      '${OWNER.email}',extensions.crypt('${PASSWORD}',extensions.gen_salt('bf')),now(),'','','','',
      '{"provider":"email","providers":["email"]}','{"display_name":"${OWNER.name}"}',now(),now());
    insert into auth.identities(id,user_id,provider_id,identity_data,provider,last_sign_in_at,created_at,updated_at)
      values ('${OWNER.id}'::uuid,'${OWNER.id}'::uuid,'${OWNER.id}',
      '{"sub":"${OWNER.id}","email":"${OWNER.email}"}','email',now(),now(),now());
    insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,
      confirmation_token,recovery_token,email_change_token_new,email_change,raw_app_meta_data,
      raw_user_meta_data,created_at,updated_at) values ('${CLIENT_OWNER.id}'::uuid,
      '00000000-0000-0000-0000-000000000000'::uuid,'authenticated','authenticated',
      '${CLIENT_OWNER.email}','x',now(),'','','','','{}','{}',now(),now());
    insert into auth.identities(id,user_id,provider_id,identity_data,provider,last_sign_in_at,created_at,updated_at)
      values ('${CLIENT_OWNER.id}'::uuid,'${CLIENT_OWNER.id}'::uuid,'${CLIENT_OWNER.id}',
      '{"sub":"${CLIENT_OWNER.id}","email":"${CLIENT_OWNER.email}"}','email',now(),now(),now());
    insert into public.organizations(id,name,timezone,timezone_confirmed,status) values
      ('${PROVIDER.id}'::uuid,'${PROVIDER.name}','America/Chicago',true,'active'),
      ('${ORGANIZATION.id}'::uuid,'${ORGANIZATION.name}','America/New_York',true,'active');
    insert into public.profiles(id,display_name,normalized_email,active_organization_id,status) values
      ('${OWNER.id}'::uuid,'${OWNER.name}','${OWNER.email}','${PROVIDER.id}'::uuid,'active'),
      ('${CLIENT_OWNER.id}'::uuid,'${CLIENT_OWNER.name}','${CLIENT_OWNER.email}','${ORGANIZATION.id}'::uuid,'active');
    insert into public.organization_memberships(id,organization_id,user_id,role,status) values
      ('${PROVIDER_MEMBERSHIP_ID}'::uuid,'${PROVIDER.id}'::uuid,'${OWNER.id}'::uuid,'owner','active'),
      ('${MEMBERSHIP_ID}'::uuid,'${ORGANIZATION.id}'::uuid,'${OWNER.id}'::uuid,'administrator','archived'),
      ('${CLIENT_OWNER_MEMBERSHIP_ID}'::uuid,'${ORGANIZATION.id}'::uuid,'${CLIENT_OWNER.id}'::uuid,'owner','active');
    insert into public.clients(id,organization_id,name,normalized_name,status,primary_account_owner_membership_id) values
      ('${CLIENT.id}'::uuid,'${ORGANIZATION.id}'::uuid,'${CLIENT.name}',pg_catalog.lower('${CLIENT.name}'),'active','${CLIENT_OWNER_MEMBERSHIP_ID}'::uuid);
    insert into public.organization_client_operations_entitlements(organization_id,enabled)
      values ('${ORGANIZATION.id}'::uuid,true)
      on conflict (organization_id) do update set enabled=excluded.enabled;
    insert into public.service_definitions(id,organization_id,code,name,status) values
      ('${FRESH_SERVICE.id}'::uuid,'${ORGANIZATION.id}'::uuid,'${FRESH_SERVICE.code}','${FRESH_SERVICE.name}','active'),
      ('${EXISTING_SERVICE.id}'::uuid,'${ORGANIZATION.id}'::uuid,'${EXISTING_SERVICE.code}','${EXISTING_SERVICE.name}','active');
    insert into public.client_services(id,organization_id,client_id,service_definition_id,status,primary_owner_membership_id,started_on) values
      ('${CLIENT_SERVICE_ID}'::uuid,'${ORGANIZATION.id}'::uuid,'${CLIENT.id}'::uuid,'${EXISTING_SERVICE.id}'::uuid,'active','${CLIENT_OWNER_MEMBERSHIP_ID}'::uuid,current_date-30);
    insert into public.service_obligations(id,organization_id,client_service_id,code,title,status,schedule_type,anchor_on) values
      ('${EXISTING_OBLIGATION_ID}'::uuid,'${ORGANIZATION.id}'::uuid,'${CLIENT_SERVICE_ID}'::uuid,'existing_visibility_review','Existing visibility review','active','weekly',current_date-7);
    insert into public.service_delivery_playbooks(id,organization_id,service_definition_id,created_by_membership_id) values
      ('${PLAYBOOK_ID}'::uuid,'${ORGANIZATION.id}'::uuid,'${FRESH_SERVICE.id}'::uuid,'${CLIENT_OWNER_MEMBERSHIP_ID}'::uuid),
      ('${EXISTING_PLAYBOOK_ID}'::uuid,'${ORGANIZATION.id}'::uuid,'${EXISTING_SERVICE.id}'::uuid,'${CLIENT_OWNER_MEMBERSHIP_ID}'::uuid);
    insert into public.service_delivery_playbook_versions(id,organization_id,playbook_id,version_number,state,revision,name,created_by_membership_id) values
      ('${PLAYBOOK_VERSION_ID}'::uuid,'${ORGANIZATION.id}'::uuid,'${PLAYBOOK_ID}'::uuid,1,'draft',1,'Visibility Launch Standard','${CLIENT_OWNER_MEMBERSHIP_ID}'::uuid),
      ('${EXISTING_PLAYBOOK_VERSION_ID}'::uuid,'${ORGANIZATION.id}'::uuid,'${EXISTING_PLAYBOOK_ID}'::uuid,1,'draft',1,'Existing Visibility Standard','${CLIENT_OWNER_MEMBERSHIP_ID}'::uuid);
    select pg_catalog.set_config('atlas.service_playbook_mutation','allowed',true);
    insert into public.service_delivery_playbook_obligation_templates(id,organization_id,playbook_version_id,family_code,title,schedule_type,first_due_offset_days,completion_evidence_required,responsible_role,display_order) values
      ('${TEMPLATE_ID}'::uuid,'${ORGANIZATION.id}'::uuid,'${PLAYBOOK_VERSION_ID}'::uuid,'visibility_kickoff','Complete visibility kickoff','one_time',0,true,'owner',1);
    update public.service_delivery_playbook_versions set state='active',revision=2,
      activated_by_membership_id='${CLIENT_OWNER_MEMBERSHIP_ID}'::uuid,
      activated_at=pg_catalog.clock_timestamp(),updated_at=pg_catalog.clock_timestamp()+interval '1 second'
      where id in ('${PLAYBOOK_VERSION_ID}'::uuid,'${EXISTING_PLAYBOOK_VERSION_ID}'::uuid);
    select pg_catalog.set_config('atlas.service_playbook_mutation','',true);
    insert into public.general_sales_opportunities(id,organization_id,title,source_type,client_id,owner_membership_id,created_by_membership_id,stage,version) values ${opportunityValues};
    insert into public.general_sales_opportunity_events(id,organization_id,opportunity_id,actor_user_id,actor_membership_id,event_type,resulting_stage,resulting_owner_name,opportunity_version) values ${eventValues};
    insert into public.general_sales_won_client_linkages(id,organization_id,opportunity_id,client_id,actor_user_id,actor_membership_id,resolution,duplicate_candidate_count,create_separate_confirmed,client_created,opportunity_event_id) values ${linkageValues};
    insert into public.general_sales_opportunity_service_interests(organization_id,opportunity_id,service_definition_id,is_primary) values
      ('${ORGANIZATION.id}'::uuid,'${OPPORTUNITIES[0][0]}'::uuid,'${FRESH_SERVICE.id}'::uuid,true),
      ('${ORGANIZATION.id}'::uuid,'${OPPORTUNITIES[2][0]}'::uuid,'${EXISTING_SERVICE.id}'::uuid,true),
      ('${ORGANIZATION.id}'::uuid,'${OPPORTUNITIES[3][0]}'::uuid,'${EXISTING_SERVICE.id}'::uuid,true);
    insert into public.won_sale_onboarding_decisions(id,organization_id,opportunity_id,won_client_linkage_id,client_id,outcome,sold_service_count,won_opportunity_version,actor_user_id,actor_membership_id) values
      ('${PARTIAL_DECISION_ID}'::uuid,'${ORGANIZATION.id}'::uuid,'${OPPORTUNITIES[2][0]}'::uuid,'${OPPORTUNITIES[2][2]}'::uuid,'${CLIENT.id}'::uuid,'services_confirmed',2,1,'${OWNER.id}'::uuid,'${MEMBERSHIP_ID}'::uuid);
    insert into public.won_sale_onboarding_decision_services(organization_id,decision_id,opportunity_id,client_id,service_definition_id,service_code_snapshot,service_name_snapshot,was_suggested) values
      ('${ORGANIZATION.id}'::uuid,'${PARTIAL_DECISION_ID}'::uuid,'${OPPORTUNITIES[2][0]}'::uuid,'${CLIENT.id}'::uuid,'${EXISTING_SERVICE.id}'::uuid,'${EXISTING_SERVICE.code}','${EXISTING_SERVICE.name}',true),
      ('${ORGANIZATION.id}'::uuid,'${PARTIAL_DECISION_ID}'::uuid,'${OPPORTUNITIES[2][0]}'::uuid,'${CLIENT.id}'::uuid,'${FRESH_SERVICE.id}'::uuid,'${FRESH_SERVICE.code}','${FRESH_SERVICE.name}',false);
    insert into public.won_sale_existing_service_links(id,organization_id,opportunity_id,decision_id,service_definition_id,client_id,client_service_id,won_opportunity_version,linked_by_user_id,linked_by_membership_id) values
      ('${PARTIAL_LINK_ID}'::uuid,'${ORGANIZATION.id}'::uuid,'${OPPORTUNITIES[2][0]}'::uuid,'${PARTIAL_DECISION_ID}'::uuid,'${EXISTING_SERVICE.id}'::uuid,'${CLIENT.id}'::uuid,'${CLIENT_SERVICE_ID}'::uuid,1,'${OWNER.id}'::uuid,'${MEMBERSHIP_ID}'::uuid);
    insert into public.won_sale_onboarding_events(id,organization_id,opportunity_id,decision_id,existing_service_link_id,service_definition_id,actor_user_id,actor_membership_id,event_type) values
      ('${PARTIAL_LINK_EVENT_ID}'::uuid,'${ORGANIZATION.id}'::uuid,'${OPPORTUNITIES[2][0]}'::uuid,'${PARTIAL_DECISION_ID}'::uuid,'${PARTIAL_LINK_ID}'::uuid,'${EXISTING_SERVICE.id}'::uuid,'${OWNER.id}'::uuid,'${MEMBERSHIP_ID}'::uuid,'existing_service_linked');
    select pg_catalog.set_config('request.jwt.claims','{"role":"service_role","sub":"${OWNER.id}"}',true);
    set local role service_role;
    select * from public.provision_managed_service_relationship(
      '${PROVIDER.id}'::uuid,'${ORGANIZATION.id}'::uuid,
      array['client_core','sales','service_delivery']::public.managed_service_scope[],
      '${PROVISION_OPERATION_ID}'::uuid);
    reset role;
    select pg_catalog.set_config('request.jwt.claim.sub','${OWNER.id}',true);
    select pg_catalog.set_config('request.jwt.claim.role','authenticated',true);
    set local role authenticated;
    select * from public.assign_managed_service_operator(
      (select relationship_key from public.get_provider_managed_relationships()),
      (select operator_key from public.get_provider_managed_operator_candidates(
        (select relationship_key from public.get_provider_managed_relationships()))
        where operator_name='${OWNER.name}'),
      'administrator',array['client_core','sales','service_delivery']::public.managed_service_scope[],
      '${ASSIGN_OPERATION_ID}'::uuid,1);
    reset role;
    set local session_replication_role=replica;
    update public.general_sales_opportunities opportunity
    set owner_membership_id=null,owner_assignment_id=assignment.id,
      owner_relationship_id=assignment.relationship_id,
      owner_provider_organization_id=assignment.provider_organization_id
    from public.managed_service_operator_assignments assignment
    where opportunity.organization_id='${ORGANIZATION.id}'::uuid
      and assignment.provider_organization_id='${PROVIDER.id}'::uuid
      and assignment.client_organization_id='${ORGANIZATION.id}'::uuid
      and assignment.operator_user_id='${OWNER.id}'::uuid;
    set local session_replication_role=origin;
    commit;`);
}

async function signIn(page: Page): Promise<void> {
  await page.goto("/login");
  await page.getByLabel("Email").fill(OWNER.email);
  await page.getByLabel("Password").fill(PASSWORD);
  await page.getByRole("button", { name: "Sign in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/u);
}

function managedAttention(page: Page) {
  return page.locator("section").filter({ has: page.getByRole("heading", { name: "Won-Sale Onboarding Attention", exact: true }) });
}

async function openManagedOpportunity(page: Page, title: string): Promise<void> {
  await page.goto("/managed-portfolio");
  const item = managedAttention(page).getByRole("listitem").filter({ hasText: title });
  await item.getByRole("button", { name: "Open Opportunity" }).click();
  await expect(page).toHaveURL(/\/sales-opportunities\/msp1_[0-9a-f]{64}$/u);
  const selected = page.getByRole("region", { name: "Selected organization" });
  await expect(selected).toContainText(ORGANIZATION.name);
  await expect(selected).toContainText(`Operating via ${PROVIDER.name}`);
}

async function returnToProvider(page: Page): Promise<void> {
  await page.getByRole("region", { name: "Selected organization" })
    .getByRole("button", { name: "Return to provider workspace" }).click();
  await expect(page).toHaveURL(/\/managed-clients$/u);
}

function renderedDate(value: string): string {
  return new Intl.DateTimeFormat("en-US", {
    year: "numeric", month: "short", day: "numeric", timeZone: "UTC",
  }).format(new Date(`${value}T00:00:00Z`));
}

test.beforeAll(setupFixture);
test.afterAll(cleanupFixture);

test("surfaces attention, activates delivery, clears the queue, and shows exact Client 360 lineage", async ({ page }) => {
  test.setTimeout(180_000);
  await signIn(page);
  await page.goto("/managed-portfolio");
  await expect(managedAttention(page).getByText(TITLES.activation)).toBeVisible();
  await expect(managedAttention(page).getByText(TITLES.partial)).toBeVisible();
  await expect(managedAttention(page).getByText("Partially handed off")).toBeVisible();
  await openManagedOpportunity(page, TITLES.activation);
  await page.getByLabel(FRESH_SERVICE.name).check();
  await page.getByRole("button", { name: "Record sold Services" }).click();
  await expect(page.getByRole("status")).toContainText("decision was recorded");
  await page.reload();
  await page.getByLabel("Primary Service owner").selectOption({ label: `${CLIENT_OWNER.name} (owner)` });
  const firstDue = runSql("select current_date::text;");
  await page.getByLabel("First delivery due date").fill(firstDue);
  await page.getByRole("button", { name: "Start Service delivery" }).click();
  await expect(page.getByRole("status")).toContainText("delivery is active");
  await returnToProvider(page);
  await page.goto("/managed-portfolio");
  await expect(managedAttention(page).getByText(TITLES.activation)).toHaveCount(0);
  await openManagedOpportunity(page, TITLES.partial);
  await page.goto(`/clients/${CLIENT.id}`);
  const lineage = page.locator("section").filter({ has: page.getByRole("heading", { name: "Won-Sale Service lineage" }) });
  await expect(lineage.getByText(TITLES.activation)).toBeVisible();
  await expect(lineage.getByText("Playbook handoff complete")).toBeVisible();
  await expect(lineage.getByText("Visibility Launch Standard")).toBeVisible();
  await expect(lineage.getByText(renderedDate(firstDue), { exact: true })).toBeVisible();
  await expect(lineage.locator("article").filter({ hasText: TITLES.activation })
    .getByText("Active", { exact: true }).first()).toBeVisible();
  expect(await page.locator("main").innerText()).not.toMatch(INTERNAL_IDENTIFIER);
  await returnToProvider(page);
});

test("records explicit no-onboarding and removes duplicate attention", async ({ page }) => {
  await signIn(page);
  await openManagedOpportunity(page, TITLES.noOnboarding);
  await page.getByRole("button", { name: "Confirm no onboarding" }).click();
  await expect(page.getByText("No Service onboarding required")).toBeVisible();
  await returnToProvider(page);
  await page.goto("/managed-portfolio");
  await expect(managedAttention(page).getByText(TITLES.noOnboarding)).toHaveCount(0);
});

test("requires an explicit user action to link an already-active exact Service", async ({ page }) => {
  await signIn(page);
  await openManagedOpportunity(page, TITLES.existing);
  await page.getByLabel(EXISTING_SERVICE.name).check();
  await page.getByRole("button", { name: "Record sold Services" }).click();
  await page.reload();
  await expect(page.getByText("Existing active Service", { exact: true })).toBeVisible();
  await page.getByRole("button", { name: "Link sale to existing Service" }).click();
  await expect(page.getByRole("status")).toContainText(
    `${EXISTING_SERVICE.name} was linked to the Won sale without changing delivery.`,
  );
  await returnToProvider(page);
  await page.goto("/managed-portfolio");
  await expect(managedAttention(page).getByText(TITLES.existing)).toHaveCount(0);
  const deliverySnapshot = runSql(`select count(*)||'|'||count(*) filter(where status='active')||'|'||
    (select count(*) from public.service_obligations where organization_id='${ORGANIZATION.id}'::uuid and client_service_id='${CLIENT_SERVICE_ID}'::uuid)
    from public.client_services where organization_id='${ORGANIZATION.id}'::uuid and id='${CLIENT_SERVICE_ID}'::uuid;`);
  expect(deliverySnapshot).toBe("1|1|1");
  expect(await page.locator("main").innerText()).not.toMatch(INTERNAL_IDENTIFIER);
});

import { spawnSync } from "node:child_process";

import { expect, test, type BrowserContext, type Page } from "@playwright/test";

const PASSWORD = "AtlasPlaybookJourneyV1!2026";
const PROVIDER_OPERATOR = {
  id: "fb810000-0000-4000-8000-000000000001",
  email: "playbook-provider@atlas-local.test",
  name: "Morgan Delivery Lead",
  providerMembershipId: "fb830000-0000-4000-8000-000000000001",
  executionMembershipId: "fb831000-0000-4000-8000-000000000001",
  assignmentId: "fb870000-0000-4000-8000-000000000001",
};
const CLIENT_OWNER = {
  id: "fb810000-0000-4000-8000-000000000002",
  email: "playbook-client-owner@atlas-local.test",
  name: "Avery Client Owner",
  membershipId: "fb830000-0000-4000-8000-000000000002",
};
const PROVIDER = {
  id: "fb820000-0000-4000-8000-000000000001",
  name: "Northstar Delivery Partners",
};
const MANAGED_CLIENT = {
  id: "fb820000-0000-4000-8000-000000000002",
  name: "Evergreen Community Health",
  clientId: "fb840000-0000-4000-8000-000000000001",
  clientName: "Evergreen Care Network",
};
const SERVICE_DEFINITION_ID = "fb850000-0000-4000-8000-000000000001";
const RELATIONSHIP_ID = "fb860000-0000-4000-8000-000000000001";
const SERVICE_CODE = "delivery_scale_review";
const SERVICE_NAME = "Delivery Scale Review";
const PLAYBOOK_NAME = "Delivery Scale Operating Standard";
const OBLIGATION_TITLE = "Review weekly delivery health";
const REQUEST_TITLE = "Approve the delivery launch brief";
const REQUEST_INSTRUCTIONS = "Review the launch brief through the agreed secure channel and confirm approval.";
const RESPONSE_NOTE = "Approved after Client leadership review.";
const COMPLETION_SUMMARY = "Reviewed delivery health and recorded the completed operating check.";
const USER_IDS = [PROVIDER_OPERATOR.id, CLIENT_OWNER.id];
const MEMBERSHIP_IDS = [
  PROVIDER_OPERATOR.providerMembershipId,
  PROVIDER_OPERATOR.executionMembershipId,
  CLIENT_OWNER.membershipId,
];
const RAW_IDENTIFIER = /(?:[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}|organization_id|membership_id|operation_id|playbook_version_id)/iu;
let fixtureReady = false;

function sqlList(values: readonly string[]): string {
  return values.map((value) => `'${value}'::uuid`).join(",");
}

function runSql(sql: string): string {
  const result = spawnSync("docker", [
    "exec", "-i", "supabase_db_atlas-app", "psql", "-U", "postgres",
    "-d", "postgres", "-v", "ON_ERROR_STOP=1", "-Atq",
  ], { input: sql, encoding: "utf8", windowsHide: true });
  if (result.status !== 0) {
    throw new Error(`Service Delivery Playbook browser fixture failed: ${result.stderr || result.stdout}`);
  }
  return result.stdout.trim();
}

function verifyFixtureIdsAreAvailable(): void {
  const collisionCount = runSql(`
    select
      (select count(*) from auth.users
       where id in (${sqlList(USER_IDS)})
          or pg_catalog.lower(email) like 'playbook-%@atlas-local.test')
      + (select count(*) from public.organizations
         where id in ('${PROVIDER.id}'::uuid, '${MANAGED_CLIENT.id}'::uuid))
      + (select count(*) from public.organization_memberships
         where id in (${sqlList(MEMBERSHIP_IDS)}))
      + (select count(*) from public.clients
         where id='${MANAGED_CLIENT.clientId}'::uuid)
      + (select count(*) from public.service_definitions
         where id='${SERVICE_DEFINITION_ID}'::uuid)
      + (select count(*) from public.managed_service_relationships
         where id='${RELATIONSHIP_ID}'::uuid)
      + (select count(*) from public.managed_service_operator_assignments
         where id='${PROVIDER_OPERATOR.assignmentId}'::uuid)
      + (select count(*) from public.service_delivery_playbooks
         where organization_id='${MANAGED_CLIENT.id}'::uuid)
      + (select count(*) from public.client_services
         where organization_id='${MANAGED_CLIENT.id}'::uuid)
      + (select count(*) from public.client_requests
         where organization_id='${MANAGED_CLIENT.id}'::uuid);
  `);
  if (collisionCount !== "0") {
    throw new Error("Service Delivery Playbook browser fixture identifiers are already in use.");
  }
}

function setupFixture(): void {
  runSql(`
    begin;
    insert into auth.users(
      id, instance_id, aud, role, email, encrypted_password,
      email_confirmed_at, confirmation_token, recovery_token,
      email_change_token_new, email_change, raw_app_meta_data,
      raw_user_meta_data, created_at, updated_at
    ) values
      ('${PROVIDER_OPERATOR.id}'::uuid, '00000000-0000-0000-0000-000000000000'::uuid,
       'authenticated', 'authenticated', '${PROVIDER_OPERATOR.email}',
       extensions.crypt('${PASSWORD}', extensions.gen_salt('bf')), now(), '', '', '', '',
       '{"provider":"email","providers":["email"]}'::jsonb,
       '{"display_name":"${PROVIDER_OPERATOR.name}"}'::jsonb, now(), now()),
      ('${CLIENT_OWNER.id}'::uuid, '00000000-0000-0000-0000-000000000000'::uuid,
       'authenticated', 'authenticated', '${CLIENT_OWNER.email}',
       extensions.crypt('${PASSWORD}', extensions.gen_salt('bf')), now(), '', '', '', '',
       '{"provider":"email","providers":["email"]}'::jsonb,
       '{"display_name":"${CLIENT_OWNER.name}"}'::jsonb, now(), now());

    insert into auth.identities(
      id, user_id, provider_id, identity_data, provider,
      last_sign_in_at, created_at, updated_at
    ) values
      ('${PROVIDER_OPERATOR.id}'::uuid, '${PROVIDER_OPERATOR.id}'::uuid,
       '${PROVIDER_OPERATOR.id}',
       '{"sub":"${PROVIDER_OPERATOR.id}","email":"${PROVIDER_OPERATOR.email}"}'::jsonb,
       'email', now(), now(), now()),
      ('${CLIENT_OWNER.id}'::uuid, '${CLIENT_OWNER.id}'::uuid,
       '${CLIENT_OWNER.id}',
       '{"sub":"${CLIENT_OWNER.id}","email":"${CLIENT_OWNER.email}"}'::jsonb,
       'email', now(), now(), now());

    insert into public.organizations(
      id, name, timezone, timezone_confirmed, status
    ) values
      ('${PROVIDER.id}'::uuid, '${PROVIDER.name}', 'America/Chicago', true, 'active'),
      ('${MANAGED_CLIENT.id}'::uuid, '${MANAGED_CLIENT.name}', 'America/New_York', true, 'active');
    insert into public.profiles(
      id, display_name, normalized_email, active_organization_id, status
    ) values
      ('${PROVIDER_OPERATOR.id}'::uuid, '${PROVIDER_OPERATOR.name}',
       '${PROVIDER_OPERATOR.email}', '${MANAGED_CLIENT.id}'::uuid, 'active'),
      ('${CLIENT_OWNER.id}'::uuid, '${CLIENT_OWNER.name}',
       '${CLIENT_OWNER.email}', '${MANAGED_CLIENT.id}'::uuid, 'active');
    insert into public.organization_memberships(
      id, organization_id, user_id, role, status
    ) values
      ('${PROVIDER_OPERATOR.providerMembershipId}'::uuid, '${PROVIDER.id}'::uuid,
       '${PROVIDER_OPERATOR.id}'::uuid, 'owner', 'active'),
      ('${PROVIDER_OPERATOR.executionMembershipId}'::uuid, '${MANAGED_CLIENT.id}'::uuid,
       '${PROVIDER_OPERATOR.id}'::uuid, 'administrator', 'archived'),
      ('${CLIENT_OWNER.membershipId}'::uuid, '${MANAGED_CLIENT.id}'::uuid,
       '${CLIENT_OWNER.id}'::uuid, 'owner', 'active');
    insert into public.clients(
      id, organization_id, name, normalized_name, status,
      primary_account_owner_membership_id
    ) values (
      '${MANAGED_CLIENT.clientId}'::uuid, '${MANAGED_CLIENT.id}'::uuid,
      '${MANAGED_CLIENT.clientName}', pg_catalog.lower('${MANAGED_CLIENT.clientName}'),
      'active', '${CLIENT_OWNER.membershipId}'::uuid
    );
    insert into public.service_definitions(
      id, organization_id, code, name, description, status
    ) values (
      '${SERVICE_DEFINITION_ID}'::uuid, '${MANAGED_CLIENT.id}'::uuid,
      '${SERVICE_CODE}', '${SERVICE_NAME}',
      'Fictional managed delivery standard for secure browser acceptance.', 'active'
    );
    insert into public.organization_client_operations_entitlements(
      organization_id, enabled
    ) values ('${MANAGED_CLIENT.id}'::uuid, true)
    on conflict (organization_id) do update set enabled=true;
    insert into public.managed_service_relationships(
      id, provider_organization_id, client_organization_id, scopes, status
    ) values (
      '${RELATIONSHIP_ID}'::uuid, '${PROVIDER.id}'::uuid, '${MANAGED_CLIENT.id}'::uuid,
      array['client_core','client_requests','service_delivery']::public.managed_service_scope[],
      'active'
    );
    insert into public.managed_service_operator_assignments(
      id, relationship_id, provider_organization_id, client_organization_id,
      operator_user_id, provider_membership_id, execution_membership_id,
      effective_role, scopes, status
    ) values (
      '${PROVIDER_OPERATOR.assignmentId}'::uuid, '${RELATIONSHIP_ID}'::uuid,
      '${PROVIDER.id}'::uuid, '${MANAGED_CLIENT.id}'::uuid,
      '${PROVIDER_OPERATOR.id}'::uuid, '${PROVIDER_OPERATOR.providerMembershipId}'::uuid,
      '${PROVIDER_OPERATOR.executionMembershipId}'::uuid, 'administrator',
      array['client_core','client_requests','service_delivery']::public.managed_service_scope[],
      'active'
    );
    update public.profiles
    set active_managed_service_assignment_id='${PROVIDER_OPERATOR.assignmentId}'::uuid
    where id='${PROVIDER_OPERATOR.id}'::uuid;
    commit;
  `);
}

function cleanupFixture(): string {
  return runSql(`
    begin;
    set local session_replication_role=replica;
    update public.profiles set active_managed_service_assignment_id=null
    where id in (${sqlList(USER_IDS)});

    delete from public.service_delivery_playbook_operations
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.service_delivery_playbook_events
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.service_delivery_playbook_application_requests
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.service_delivery_playbook_application_obligations
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.service_delivery_playbook_applications
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.client_request_operations
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.client_request_events
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.client_requests
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.service_occurrence_operation_results
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.service_occurrence_operations
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.service_occurrence_resolution_evidence
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.service_obligation_occurrences
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.service_obligation_operations
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.service_obligation_events
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.service_obligations
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.client_service_operations
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.client_service_events
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.client_services
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.service_delivery_playbook_request_templates
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.service_delivery_playbook_obligation_templates
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.service_delivery_playbook_versions
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.service_delivery_playbooks
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.managed_service_control_operations
    where relationship_id='${RELATIONSHIP_ID}'::uuid
       or assignment_id='${PROVIDER_OPERATOR.assignmentId}'::uuid;
    delete from public.managed_service_events
    where relationship_id='${RELATIONSHIP_ID}'::uuid;
    delete from public.managed_service_operator_assignments
    where id='${PROVIDER_OPERATOR.assignmentId}'::uuid;
    delete from public.managed_service_relationships
    where id='${RELATIONSHIP_ID}'::uuid;
    delete from public.service_definitions
    where id='${SERVICE_DEFINITION_ID}'::uuid;
    delete from public.clients where id='${MANAGED_CLIENT.clientId}'::uuid;
    delete from public.organization_direct_mail_entitlements
    where organization_id in ('${PROVIDER.id}'::uuid, '${MANAGED_CLIENT.id}'::uuid);
    delete from public.organization_client_operations_entitlements
    where organization_id in ('${PROVIDER.id}'::uuid, '${MANAGED_CLIENT.id}'::uuid);
    delete from public.organization_memberships where id in (${sqlList(MEMBERSHIP_IDS)});
    delete from public.profiles where id in (${sqlList(USER_IDS)});
    delete from public.organizations
    where id in ('${PROVIDER.id}'::uuid, '${MANAGED_CLIENT.id}'::uuid);
    delete from auth.identities where user_id in (${sqlList(USER_IDS)});
    delete from auth.users where id in (${sqlList(USER_IDS)});
    set local session_replication_role=origin;
    commit;

    select
      (select count(*) from auth.users where id in (${sqlList(USER_IDS)}))
      + (select count(*) from public.organizations
         where id in ('${PROVIDER.id}'::uuid, '${MANAGED_CLIENT.id}'::uuid))
      + (select count(*) from public.organization_memberships
         where id in (${sqlList(MEMBERSHIP_IDS)}))
      + (select count(*) from public.clients where id='${MANAGED_CLIENT.clientId}'::uuid)
      + (select count(*) from public.service_definitions where id='${SERVICE_DEFINITION_ID}'::uuid)
      + (select count(*) from public.managed_service_relationships
         where id='${RELATIONSHIP_ID}'::uuid)
      + (select count(*) from public.managed_service_operator_assignments
         where id='${PROVIDER_OPERATOR.assignmentId}'::uuid)
      + (select count(*) from public.service_delivery_playbooks
         where organization_id='${MANAGED_CLIENT.id}'::uuid)
      + (select count(*) from public.service_delivery_playbook_versions
         where organization_id='${MANAGED_CLIENT.id}'::uuid)
      + (select count(*) from public.service_delivery_playbook_applications
         where organization_id='${MANAGED_CLIENT.id}'::uuid)
      + (select count(*) from public.client_services
         where organization_id='${MANAGED_CLIENT.id}'::uuid)
      + (select count(*) from public.service_obligations
         where organization_id='${MANAGED_CLIENT.id}'::uuid)
      + (select count(*) from public.client_requests
         where organization_id='${MANAGED_CLIENT.id}'::uuid)
      + (select count(*) from public.managed_service_events
         where relationship_id='${RELATIONSHIP_ID}'::uuid);
  `);
}

async function signIn(page: Page, email: string): Promise<void> {
  await page.goto("/login");
  await page.getByLabel("Email").fill(email);
  await page.getByLabel("Password").fill(PASSWORD);
  await page.getByRole("button", { name: "Sign in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/, { timeout: 30_000 });
}

async function closeContext(context: BrowserContext | undefined): Promise<void> {
  if (context) await context.close();
}

function dateInputValue(daysFromToday: number): string {
  const value = new Date();
  value.setUTCDate(value.getUTCDate() + daysFromToday);
  return value.toISOString().slice(0, 10);
}

async function expectNoRawIdentifiers(page: Page, selector = "main"): Promise<void> {
  const surface = page.locator(selector);
  await expect(surface).toBeVisible();
  expect(await surface.innerText()).not.toMatch(RAW_IDENTIFIER);
  expect(await surface.innerHTML()).not.toMatch(RAW_IDENTIFIER);
}

test.beforeAll(() => {
  verifyFixtureIdsAreAvailable();
  setupFixture();
  fixtureReady = true;
});

test.afterAll(() => {
  if (!fixtureReady) return;
  expect(cleanupFixture()).toBe("0");
});

test("builds and applies a versioned Playbook, then projects its full Client activity", async ({ browser }) => {
  test.setTimeout(240_000);
  let providerContext: BrowserContext | undefined;
  let clientContext: BrowserContext | undefined;

  try {
    providerContext = await browser.newContext();
    const providerPage = await providerContext.newPage();
    await signIn(providerPage, PROVIDER_OPERATOR.email);

    await providerPage.goto("/services");
    const serviceCard = providerPage.locator("article").filter({ hasText: SERVICE_NAME });
    await expect(serviceCard).toBeVisible();
    await serviceCard.getByRole("link", { name: "Delivery Playbook" }).click();
    await expect(providerPage).toHaveURL(new RegExp(`/services/${SERVICE_CODE}/playbooks$`));
    await expect(providerPage.getByRole("heading", { name: "Turn a Service promise into repeatable delivery" })).toBeVisible();
    await expectNoRawIdentifiers(providerPage);

    await providerPage.getByLabel("Playbook name").fill(PLAYBOOK_NAME);
    await providerPage.getByLabel("Purpose and operating context")
      .fill("A deterministic weekly delivery standard for managed Client work.");
    const createPost = providerPage.waitForResponse((response) =>
      response.request().method() === "POST" && response.url().includes(`/services/${SERVICE_CODE}/playbooks`));
    await providerPage.getByRole("button", { name: "Create draft Playbook" }).click();
    expect((await createPost).ok()).toBe(true);
    await expect(providerPage.getByRole("status")).toContainText("Draft Playbook created.");

    await providerPage.getByLabel("Obligation 1 template key").fill("weekly_delivery_health");
    await providerPage.getByLabel("Obligation 1 title").fill(OBLIGATION_TITLE);
    await providerPage.getByLabel("Obligation 1 cadence").selectOption("weekly");
    await providerPage.getByLabel("Obligation 1 instructions")
      .fill("Review delivery evidence and record a nonblank completion summary.");
    await providerPage.getByLabel("Obligation 1 due offset").fill("0");
    await providerPage.getByRole("button", { name: "Add Client Request" }).click();
    await providerPage.getByLabel("Request 1 template key").fill("launch_brief_approval");
    await providerPage.getByLabel("Request 1 title").fill(REQUEST_TITLE);
    await providerPage.getByLabel("Request 1 kind").selectOption("approval");
    await providerPage.getByLabel("Request 1 instructions").fill(REQUEST_INSTRUCTIONS);
    await providerPage.getByLabel("Request 1 channel").selectOption("email");
    await providerPage.getByLabel("Request 1 sensitivity").selectOption("standard");
    await providerPage.getByLabel("Request 1 due offset").fill("1");
    const savePost = providerPage.waitForResponse((response) =>
      response.request().method() === "POST" && response.url().includes(`/services/${SERVICE_CODE}/playbooks`));
    await providerPage.getByRole("button", { name: "Save draft configuration" }).click();
    expect((await savePost).ok()).toBe(true);
    await expect(providerPage.getByRole("status")).toContainText("Draft Playbook saved.");

    await providerPage.reload();
    await expect(providerPage.getByText("Revision 2. Saving replaces this draft configuration atomically."))
      .toBeVisible();

    await providerPage.getByText("Review and activate version 1").click();
    const activatePost = providerPage.waitForResponse((response) =>
      response.request().method() === "POST" && response.url().includes(`/services/${SERVICE_CODE}/playbooks`));
    await providerPage.getByRole("button", { name: "Activate this version" }).click();
    expect((await activatePost).ok()).toBe(true);
    await expect(providerPage.getByText("Launch a Client Service from version 1")).toBeVisible();

    const clientChoice = providerPage.locator('select[name="client"]');
    const ownerChoice = providerPage.locator('select[name="owner"]');
    await expect(clientChoice).toContainText(MANAGED_CLIENT.clientName);
    await expect(ownerChoice).toContainText(`${CLIENT_OWNER.name} (Owner)`);
    await clientChoice.selectOption("0", { timeout: 10_000 });
    await ownerChoice.selectOption("0", { timeout: 10_000 });
    await providerPage.getByLabel("First delivery date", { exact: true })
      .fill(dateInputValue(7), { timeout: 10_000 });
    const applyPost = providerPage.waitForResponse((response) =>
      response.request().method() === "POST" && response.url().includes(`/services/${SERVICE_CODE}/playbooks`));
    await providerPage.getByRole("button", { name: "Apply Playbook and launch Service" }).click();
    expect((await applyPost).ok()).toBe(true);
    await expect(providerPage.getByRole("status"))
      .toContainText("Client Service launched with 1 obligations and 1 Client Requests.");
    await expectNoRawIdentifiers(providerPage);

    await providerPage.goto(`/clients/${MANAGED_CLIENT.clientId}`);
    await expect(providerPage.getByRole("region", { name: "Client 360" })).toBeVisible();
    const providerTimeline = providerPage.locator('section[aria-labelledby="client-activity-heading"]');
    await expect(providerTimeline.getByText("Service assigned to Client.", { exact: true })).toBeVisible();
    await expect(providerTimeline.getByText("Service owner changed.", { exact: true })).toBeVisible();
    await expect(providerTimeline.getByText("Client Service activated.", { exact: true })).toBeVisible();
    await expect(providerTimeline.getByText("Client Request created.", { exact: true })).toBeVisible();
    await expect(providerTimeline.getByText(SERVICE_NAME, { exact: true })).toHaveCount(3);
    await expect(providerTimeline.getByText(REQUEST_TITLE, { exact: true })).toBeVisible();
    expect(await providerPage.locator("body").innerText()).not.toMatch(RAW_IDENTIFIER);

    const requestSection = providerPage.locator('section[aria-labelledby="client-requests-heading"]');
    const providerRequestLink = requestSection.getByRole("link").filter({ hasText: REQUEST_TITLE });
    await expect(providerRequestLink).toBeVisible();
    const providerRequestPath = await providerRequestLink.getAttribute("href");
    expect(providerRequestPath).toMatch(/^\/client-requests\/msp1_[0-9a-f]{64}$/u);

    clientContext = await browser.newContext();
    const clientPage = await clientContext.newPage();
    await signIn(clientPage, CLIENT_OWNER.email);
    await clientPage.goto(`/clients/${MANAGED_CLIENT.clientId}`);
    const clientRequestSection = clientPage.locator('section[aria-labelledby="client-requests-heading"]');
    const clientRequestLink = clientRequestSection.getByRole("link").filter({ hasText: REQUEST_TITLE });
    await expect(clientRequestLink).toBeVisible();
    await clientRequestLink.click();
    await expect(clientPage.getByRole("heading", { level: 1, name: "Client Request" })).toBeVisible();
    await clientPage.getByLabel("Response outcome").selectOption("approved");
    await clientPage.getByLabel("Response note (optional)").fill(RESPONSE_NOTE);
    const responsePost = clientPage.waitForResponse((response) =>
      response.request().method() === "POST" && response.url().includes("/client-requests/"));
    await clientPage.getByRole("button", { name: "Record response" }).click();
    expect((await responsePost).ok()).toBe(true);
    await expect(clientPage.getByText("received", { exact: true }).first()).toBeVisible();

    await providerPage.goto(`/clients/${MANAGED_CLIENT.clientId}`);
    const responseTimeline = providerPage.locator('section[aria-labelledby="client-activity-heading"]');
    await expect(responseTimeline.getByText("Client response received.", { exact: true })).toBeVisible();
    await providerPage.goto(providerRequestPath!);
    await expect(providerPage.getByText(RESPONSE_NOTE, { exact: true })).toBeVisible();
    const resolvePost = providerPage.waitForResponse((response) =>
      response.request().method() === "POST" && response.url().includes("/client-requests/"));
    await providerPage.getByRole("button", { name: "Resolve request" }).click();
    expect((await resolvePost).ok()).toBe(true);
    await expect(providerPage.getByText("resolved", { exact: true }).first()).toBeVisible();

    const [clientServiceId, obligationId] = runSql(`
      select client_service.id::text || '|' || obligation.id::text
      from public.client_services as client_service
      join public.service_obligations as obligation
        on obligation.organization_id=client_service.organization_id
        and obligation.client_service_id=client_service.id
      where client_service.organization_id='${MANAGED_CLIENT.id}'::uuid
        and client_service.client_id='${MANAGED_CLIENT.clientId}'::uuid
        and obligation.title='${OBLIGATION_TITLE}';
    `).split("|");
    if (!clientServiceId || !obligationId) {
      throw new Error("Applied Playbook obligation lineage was not established.");
    }

    // Advance only disposable fixture evidence so the real recurrence UI can prove completion.
    runSql(`
      set session_replication_role=replica;
      update public.client_services
      set started_on=(pg_catalog.timezone(
        'America/New_York', pg_catalog.statement_timestamp()
      )::date-14)
      where id='${clientServiceId}'::uuid;
      update public.service_obligations
      set anchor_on=(pg_catalog.timezone(
        'America/New_York', pg_catalog.statement_timestamp()
      )::date-14)
      where id='${obligationId}'::uuid;
      update public.client_service_events
      set created_at=(pg_catalog.timezone(
        'America/New_York', pg_catalog.statement_timestamp()
      )::date-10)::timestamp at time zone 'America/New_York'
      where client_service_id='${clientServiceId}'::uuid
        and event_type='activated';
      update public.service_obligation_events
      set created_at=(pg_catalog.timezone(
        'America/New_York', pg_catalog.statement_timestamp()
      )::date-10)::timestamp at time zone 'America/New_York'
      where service_obligation_id='${obligationId}'::uuid
        and event_type='activated';
      set session_replication_role=origin;
    `);

    await clientPage.goto(
      `/clients/${MANAGED_CLIENT.clientId}/services/${clientServiceId}/obligations/${obligationId}`,
    );
    await expect(clientPage.getByRole("heading", { level: 1, name: OBLIGATION_TITLE })).toBeVisible();
    await clientPage.getByRole("button", { name: "Materialize due occurrences" }).click();
    await expect(clientPage.getByRole("status")).toContainText("2 occurrences created.");
    const occurrenceDates = runSql(`
      select pg_catalog.string_agg(scheduled_on::text, '|' order by scheduled_on)
      from public.service_obligation_occurrences
      where service_obligation_id='${obligationId}'::uuid;
    `).split("|");
    expect(occurrenceDates).toHaveLength(2);
    const completedOn = occurrenceDates[0];
    const nextOn = occurrenceDates[1];

    await providerPage.getByRole("button", { name: "Return to provider workspace" }).click();
    await expect(providerPage).toHaveURL(/\/managed-clients$/u);
    await providerPage.goto("/managed-portfolio");
    const humanActionSection = providerPage.getByRole("heading", {
      name: "Human Action Required",
    }).locator("xpath=../..");
    const completedCard = humanActionSection.locator("li")
      .filter({ hasText: OBLIGATION_TITLE })
      .filter({ hasText: completedOn });
    await completedCard.getByRole("button", { name: "Open exact work" }).click();
    await expect(providerPage).toHaveURL(/\/managed-work\/msp1_[0-9a-f]{64}$/u);
    const completeButton = providerPage.getByRole("button", { name: "Complete Service work" });
    const completionForm = completeButton.locator("xpath=ancestor::form");
    await completionForm.getByLabel("Resolution note").fill(COMPLETION_SUMMARY);
    await completeButton.click();
    await expect.poll(() => runSql(`
      select status from public.service_obligation_occurrences
      where service_obligation_id='${obligationId}'::uuid
        and scheduled_on='${completedOn}'::date;
    `)).toBe("satisfied");
    await providerPage.getByRole("button", { name: "Return to provider workspace" }).click();
    await expect(providerPage).toHaveURL(/\/managed-clients$/u);
    await providerPage.goto("/managed-portfolio");
    const nextCard = providerPage.getByRole("heading", {
      name: "Human Action Required",
    }).locator("xpath=../..").locator("li")
      .filter({ hasText: OBLIGATION_TITLE })
      .filter({ hasText: nextOn });
    await expect(nextCard).toBeVisible();

    await clientPage.goto(`/clients/${MANAGED_CLIENT.clientId}`);
    const resolvedTimeline = clientPage.locator('section[aria-labelledby="client-activity-heading"]');
    await expect(resolvedTimeline.getByText("Client Request resolved.", { exact: true })).toBeVisible();
    await expect(resolvedTimeline.getByText("Service work scheduled.", { exact: true })).toHaveCount(2);
    await expect(resolvedTimeline.getByText("Service work completed.", { exact: true })).toBeVisible();
    await expect(resolvedTimeline.getByText(COMPLETION_SUMMARY, { exact: true })).toHaveCount(0);
    await expect(resolvedTimeline.getByText(REQUEST_TITLE, { exact: true })).toHaveCount(3);
    expect(await clientPage.locator("body").innerText()).not.toMatch(RAW_IDENTIFIER);
  } finally {
    await closeContext(clientContext);
    await closeContext(providerContext);
  }
});

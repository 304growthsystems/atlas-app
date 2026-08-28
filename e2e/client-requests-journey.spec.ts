import { spawnSync } from "node:child_process";

import { expect, test, type BrowserContext, type Page } from "@playwright/test";

const PASSWORD = "AtlasClientRequestsV1!2026";
const PROVIDER_OPERATOR = {
  id: "fa710000-0000-4000-8000-000000000001",
  email: "client-request-provider@atlas-local.test",
  name: "Parker Request Operator",
  providerMembershipId: "fa730000-0000-4000-8000-000000000001",
  executionMembershipId: "fa731000-0000-4000-8000-000000000001",
  assignmentId: "fa760000-0000-4000-8000-000000000001",
};
const REDACTED_OPERATOR = {
  id: "fa710000-0000-4000-8000-000000000002",
  email: "client-request-redacted@atlas-local.test",
  name: "Reese Restricted Operator",
  providerMembershipId: "fa730000-0000-4000-8000-000000000002",
  executionMembershipId: "fa731000-0000-4000-8000-000000000002",
  assignmentId: "fa760000-0000-4000-8000-000000000002",
};
const UNASSIGNED_OPERATOR = {
  id: "fa710000-0000-4000-8000-000000000003",
  email: "client-request-unassigned@atlas-local.test",
  name: "Uma Unassigned Operator",
  providerMembershipId: "fa730000-0000-4000-8000-000000000003",
};
const CLIENT_OWNER = {
  id: "fa710000-0000-4000-8000-000000000004",
  email: "client-request-owner@atlas-local.test",
  name: "Cameron Client Owner",
  membershipId: "fa730000-0000-4000-8000-000000000004",
};
const PROVIDER = {
  id: "fa720000-0000-4000-8000-000000000001",
  name: "Northline Client Operations",
};
const MANAGED_CLIENT = {
  id: "fa720000-0000-4000-8000-000000000002",
  name: "Bluebird Community Health",
  clientId: "fa740000-0000-4000-8000-000000000001",
  clientName: "Bluebird Care Network",
};
const RELATIONSHIP_ID = "fa750000-0000-4000-8000-000000000001";
const REQUEST_TITLE = "Approve the autumn patient welcome guide";
const REQUEST_INSTRUCTIONS = "Review the final welcome guide and confirm that the service details are accurate.";
const RESPONSE_NOTE = "Approved after the Client leadership review.";
const FORGED_REQUEST_PATH = `/client-requests/msp1_${"a".repeat(64)}`;
const RAW_UUID = /[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}/iu;

const USER_IDS = [
  PROVIDER_OPERATOR.id,
  REDACTED_OPERATOR.id,
  UNASSIGNED_OPERATOR.id,
  CLIENT_OWNER.id,
];
const MEMBERSHIP_IDS = [
  PROVIDER_OPERATOR.providerMembershipId,
  PROVIDER_OPERATOR.executionMembershipId,
  REDACTED_OPERATOR.providerMembershipId,
  REDACTED_OPERATOR.executionMembershipId,
  UNASSIGNED_OPERATOR.providerMembershipId,
  CLIENT_OWNER.membershipId,
];
const ASSIGNMENT_IDS = [PROVIDER_OPERATOR.assignmentId, REDACTED_OPERATOR.assignmentId];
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
    throw new Error(`Client Request browser fixture failed: ${result.stderr || result.stdout}`);
  }
  return result.stdout.trim();
}

function verifyFixtureIdsAreAvailable(): void {
  const collisionCount = runSql(`
    select
      (select count(*) from auth.users
       where id in (${sqlList(USER_IDS)})
          or pg_catalog.lower(email) like 'client-request-%@atlas-local.test')
      + (select count(*) from public.organizations
         where id in ('${PROVIDER.id}'::uuid, '${MANAGED_CLIENT.id}'::uuid))
      + (select count(*) from public.organization_memberships
         where id in (${sqlList(MEMBERSHIP_IDS)}))
      + (select count(*) from public.clients
         where id='${MANAGED_CLIENT.clientId}'::uuid)
      + (select count(*) from public.managed_service_relationships
         where id='${RELATIONSHIP_ID}'::uuid)
      + (select count(*) from public.managed_service_operator_assignments
         where id in (${sqlList(ASSIGNMENT_IDS)}))
      + (select count(*) from public.client_requests
         where organization_id='${MANAGED_CLIENT.id}'::uuid);
  `);
  if (collisionCount !== "0") {
    throw new Error("Client Request browser fixture identifiers are already in use.");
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
      ('${REDACTED_OPERATOR.id}'::uuid, '00000000-0000-0000-0000-000000000000'::uuid,
       'authenticated', 'authenticated', '${REDACTED_OPERATOR.email}',
       extensions.crypt('${PASSWORD}', extensions.gen_salt('bf')), now(), '', '', '', '',
       '{"provider":"email","providers":["email"]}'::jsonb,
       '{"display_name":"${REDACTED_OPERATOR.name}"}'::jsonb, now(), now()),
      ('${UNASSIGNED_OPERATOR.id}'::uuid, '00000000-0000-0000-0000-000000000000'::uuid,
       'authenticated', 'authenticated', '${UNASSIGNED_OPERATOR.email}',
       extensions.crypt('${PASSWORD}', extensions.gen_salt('bf')), now(), '', '', '', '',
       '{"provider":"email","providers":["email"]}'::jsonb,
       '{"display_name":"${UNASSIGNED_OPERATOR.name}"}'::jsonb, now(), now()),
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
      ('${REDACTED_OPERATOR.id}'::uuid, '${REDACTED_OPERATOR.id}'::uuid,
       '${REDACTED_OPERATOR.id}',
       '{"sub":"${REDACTED_OPERATOR.id}","email":"${REDACTED_OPERATOR.email}"}'::jsonb,
       'email', now(), now(), now()),
      ('${UNASSIGNED_OPERATOR.id}'::uuid, '${UNASSIGNED_OPERATOR.id}'::uuid,
       '${UNASSIGNED_OPERATOR.id}',
       '{"sub":"${UNASSIGNED_OPERATOR.id}","email":"${UNASSIGNED_OPERATOR.email}"}'::jsonb,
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
      ('${REDACTED_OPERATOR.id}'::uuid, '${REDACTED_OPERATOR.name}',
       '${REDACTED_OPERATOR.email}', '${MANAGED_CLIENT.id}'::uuid, 'active'),
      ('${UNASSIGNED_OPERATOR.id}'::uuid, '${UNASSIGNED_OPERATOR.name}',
       '${UNASSIGNED_OPERATOR.email}', '${PROVIDER.id}'::uuid, 'active'),
      ('${CLIENT_OWNER.id}'::uuid, '${CLIENT_OWNER.name}',
       '${CLIENT_OWNER.email}', '${MANAGED_CLIENT.id}'::uuid, 'active');
    insert into public.organization_memberships(
      id, organization_id, user_id, role, status
    ) values
      ('${PROVIDER_OPERATOR.providerMembershipId}'::uuid, '${PROVIDER.id}'::uuid,
       '${PROVIDER_OPERATOR.id}'::uuid, 'owner', 'active'),
      ('${REDACTED_OPERATOR.providerMembershipId}'::uuid, '${PROVIDER.id}'::uuid,
       '${REDACTED_OPERATOR.id}'::uuid, 'salesperson', 'active'),
      ('${UNASSIGNED_OPERATOR.providerMembershipId}'::uuid, '${PROVIDER.id}'::uuid,
       '${UNASSIGNED_OPERATOR.id}'::uuid, 'salesperson', 'active'),
      ('${CLIENT_OWNER.membershipId}'::uuid, '${MANAGED_CLIENT.id}'::uuid,
       '${CLIENT_OWNER.id}'::uuid, 'owner', 'active'),
      ('${PROVIDER_OPERATOR.executionMembershipId}'::uuid, '${MANAGED_CLIENT.id}'::uuid,
       '${PROVIDER_OPERATOR.id}'::uuid, 'administrator', 'archived'),
      ('${REDACTED_OPERATOR.executionMembershipId}'::uuid, '${MANAGED_CLIENT.id}'::uuid,
       '${REDACTED_OPERATOR.id}'::uuid, 'salesperson', 'archived');
    insert into public.clients(
      id, organization_id, name, normalized_name, status,
      primary_account_owner_membership_id
    ) values (
      '${MANAGED_CLIENT.clientId}'::uuid, '${MANAGED_CLIENT.id}'::uuid,
      '${MANAGED_CLIENT.clientName}', pg_catalog.lower('${MANAGED_CLIENT.clientName}'),
      'active', '${CLIENT_OWNER.membershipId}'::uuid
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
    ) values
      ('${PROVIDER_OPERATOR.assignmentId}'::uuid, '${RELATIONSHIP_ID}'::uuid,
       '${PROVIDER.id}'::uuid, '${MANAGED_CLIENT.id}'::uuid,
       '${PROVIDER_OPERATOR.id}'::uuid, '${PROVIDER_OPERATOR.providerMembershipId}'::uuid,
       '${PROVIDER_OPERATOR.executionMembershipId}'::uuid, 'administrator',
       array['client_core','client_requests','service_delivery']::public.managed_service_scope[],
       'active'),
      ('${REDACTED_OPERATOR.assignmentId}'::uuid, '${RELATIONSHIP_ID}'::uuid,
       '${PROVIDER.id}'::uuid, '${MANAGED_CLIENT.id}'::uuid,
       '${REDACTED_OPERATOR.id}'::uuid, '${REDACTED_OPERATOR.providerMembershipId}'::uuid,
       '${REDACTED_OPERATOR.executionMembershipId}'::uuid, 'salesperson',
       array['client_core','client_requests','service_delivery']::public.managed_service_scope[],
       'active');
    update public.profiles set active_managed_service_assignment_id = case id
      when '${PROVIDER_OPERATOR.id}'::uuid then '${PROVIDER_OPERATOR.assignmentId}'::uuid
      when '${REDACTED_OPERATOR.id}'::uuid then '${REDACTED_OPERATOR.assignmentId}'::uuid
      end
    where id in ('${PROVIDER_OPERATOR.id}'::uuid, '${REDACTED_OPERATOR.id}'::uuid);
    commit;
  `);
}

function cleanupFixture(): string {
  return runSql(`
    begin;
    set local session_replication_role=replica;
    update public.profiles set active_managed_service_assignment_id=null
    where id in (${sqlList(USER_IDS)});
    delete from public.client_action_notification_operations
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.client_action_notification_receipt_events
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.client_action_notification_receipts
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.client_request_operations
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.client_request_events
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.client_requests
    where organization_id='${MANAGED_CLIENT.id}'::uuid;
    delete from public.managed_service_control_operations
    where relationship_id='${RELATIONSHIP_ID}'::uuid
       or assignment_id in (${sqlList(ASSIGNMENT_IDS)});
    delete from public.managed_service_events
    where relationship_id='${RELATIONSHIP_ID}'::uuid;
    delete from public.managed_service_operator_assignments
    where id in (${sqlList(ASSIGNMENT_IDS)});
    delete from public.managed_service_relationships
    where id='${RELATIONSHIP_ID}'::uuid;
    delete from public.clients where id='${MANAGED_CLIENT.clientId}'::uuid;
    delete from public.organization_memberships where id in (${sqlList(MEMBERSHIP_IDS)});
    delete from public.organization_direct_mail_entitlements
    where organization_id in ('${PROVIDER.id}'::uuid, '${MANAGED_CLIENT.id}'::uuid);
    delete from public.organization_client_operations_entitlements
    where organization_id in ('${PROVIDER.id}'::uuid, '${MANAGED_CLIENT.id}'::uuid);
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
      + (select count(*) from public.managed_service_relationships
         where id='${RELATIONSHIP_ID}'::uuid)
      + (select count(*) from public.managed_service_operator_assignments
         where id in (${sqlList(ASSIGNMENT_IDS)}))
      + (select count(*) from public.client_requests
         where organization_id='${MANAGED_CLIENT.id}'::uuid)
      + (select count(*) from public.client_action_notification_receipts
         where organization_id='${MANAGED_CLIENT.id}'::uuid)
      + (select count(*) from public.client_action_notification_receipt_events
         where organization_id='${MANAGED_CLIENT.id}'::uuid)
      + (select count(*) from public.client_action_notification_operations
         where organization_id='${MANAGED_CLIENT.id}'::uuid);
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

async function closeContext(context: BrowserContext | undefined): Promise<void> {
  if (context) await context.close();
}

function dateInputValue(daysFromToday: number): string {
  const value = new Date();
  value.setUTCDate(value.getUTCDate() + daysFromToday);
  return value.toISOString().slice(0, 10);
}

test.beforeAll(() => {
  verifyFixtureIdsAreAvailable();
  setupFixture();
  fixtureReady = true;
});

test.afterAll(() => {
  if (!fixtureReady) return;
  const residue = cleanupFixture();
  expect(residue).toBe("0");
});

test("moves one restricted Client Request through Client response and provider review without authority bleed", async ({ browser }) => {
  test.setTimeout(240_000);
  let providerContext: BrowserContext | undefined;
  let redactedContext: BrowserContext | undefined;
  let unassignedContext: BrowserContext | undefined;
  let clientContext: BrowserContext | undefined;

  try {
    providerContext = await browser.newContext();
    const providerPage = await providerContext.newPage();
    await signIn(providerPage, PROVIDER_OPERATOR.email);
    await providerPage.goto(`/clients/${MANAGED_CLIENT.clientId}`);
    await expect(providerPage.getByRole("region", { name: "Client 360" })).toBeVisible();

    const requestSection = providerPage.locator("section").filter({
      has: providerPage.getByRole("heading", { name: "Client Requests", exact: true }),
    });
    await requestSection.getByLabel("Request kind").selectOption("approval");
    await requestSection.getByLabel("Safe title").fill(REQUEST_TITLE);
    await requestSection.getByLabel("Instructions").fill(REQUEST_INSTRUCTIONS);
    await requestSection.getByLabel("Due date (optional)").fill(dateInputValue(-2));
    await requestSection.getByLabel("Sensitivity").selectOption("restricted");
    const createResponse = providerPage.waitForResponse((response) =>
      response.request().method() === "POST" && response.url().includes(`/clients/${MANAGED_CLIENT.clientId}`));
    await requestSection.getByRole("button", { name: "Create Client Request" }).click();
    expect((await createResponse).ok()).toBe(true);
    await expect(requestSection.getByRole("status"))
      .toContainText("Client Request created. It is now Waiting on Client.");

    const providerRequestLink = requestSection.getByRole("link").filter({ hasText: REQUEST_TITLE });
    await expect(providerRequestLink).toBeVisible();
    const providerRequestPath = await providerRequestLink.getAttribute("href");
    expect(providerRequestPath).toMatch(/^\/client-requests\/msp1_[0-9a-f]{64}$/u);
    expect(await providerPage.locator("body").innerText()).not.toMatch(RAW_UUID);

    await providerPage.getByRole("region", { name: "Selected organization" })
      .getByRole("button", { name: "Return to provider workspace" }).click();
    await expect(providerPage).toHaveURL(/\/managed-clients$/);
    await providerPage.goto("/managed-portfolio");
    const waitingSection = providerPage.locator("section").filter({
      has: providerPage.getByRole("heading", { name: "Waiting on Client", exact: true }),
    });
    const waitingRequest = waitingSection.getByRole("listitem").filter({ hasText: REQUEST_TITLE });
    await expect(waitingRequest).toBeVisible();
    await expect(waitingRequest).toContainText(MANAGED_CLIENT.name);
    await expect(waitingRequest).toContainText(MANAGED_CLIENT.clientName);
    await expect(waitingRequest).toContainText("Overdue");
    await expect(waitingRequest).toContainText("Client responsible");

    redactedContext = await browser.newContext();
    const redactedPage = await redactedContext.newPage();
    await signIn(redactedPage, REDACTED_OPERATOR.email);
    await redactedPage.goto("/dashboard");
    const redactedRequestSection = redactedPage.locator("section").filter({
      has: redactedPage.getByRole("heading", { name: "Client Request Attention", exact: true }),
    });
    const redactedItem = redactedRequestSection.getByRole("listitem").filter({
      hasText: "Restricted request",
    });
    const redactedLink = redactedItem.getByRole("link", { name: "Open Client Request" });
    await expect(redactedLink).toBeVisible();
    await expect(redactedPage.getByText(REQUEST_TITLE, { exact: true })).toHaveCount(0);
    await expect(redactedPage.getByText(REQUEST_INSTRUCTIONS, { exact: true })).toHaveCount(0);
    await redactedLink.click();
    await expect(redactedPage.getByRole("heading", { name: "Request details are restricted" }))
      .toBeVisible();
    await expect(redactedPage.getByText(REQUEST_TITLE, { exact: true })).toHaveCount(0);
    await expect(redactedPage.getByText(REQUEST_INSTRUCTIONS, { exact: true })).toHaveCount(0);
    expect(await redactedPage.locator("body").innerText()).not.toMatch(RAW_UUID);

    unassignedContext = await browser.newContext();
    const unassignedPage = await unassignedContext.newPage();
    await signIn(unassignedPage, UNASSIGNED_OPERATOR.email);
    await expectCoarseDenial(unassignedPage, providerRequestPath!);
    await expectCoarseDenial(unassignedPage, FORGED_REQUEST_PATH);
    expect(await unassignedPage.locator("body").innerText()).not.toMatch(RAW_UUID);

    clientContext = await browser.newContext();
    const clientPage = await clientContext.newPage();
    await signIn(clientPage, CLIENT_OWNER.email);
    await clientPage.setViewportSize({ width: 390, height: 844 });
    await clientPage.goto("/client-home");
    await expect(clientPage.getByRole("heading", { name: "Needs your attention", exact: true }))
      .toBeVisible();
    await expect(clientPage.getByText("A private Client Request needs your attention."))
      .toBeVisible();
    await expect(clientPage.getByText(REQUEST_TITLE, { exact: true })).toHaveCount(0);
    const clientRequestLink = clientPage.getByRole("link", { name: "Respond to Request" });
    const clientRequestPath = await clientRequestLink.getAttribute("href");
    expect(clientRequestPath).toMatch(/^\/client-requests\/msp1_[0-9a-f]{64}$/u);
    expect(clientRequestPath).not.toBe(providerRequestPath);
    const clientHomeViewport = await clientPage.evaluate(() => ({
      clientWidth: document.documentElement.clientWidth,
      scrollWidth: document.documentElement.scrollWidth,
    }));
    expect(clientHomeViewport.scrollWidth).toBeLessThanOrEqual(clientHomeViewport.clientWidth);
    await clientPage.goto("/notifications");
    await expect(clientPage.getByRole("heading", { level: 1, name: "Notifications" }))
      .toBeVisible();
    await expect(clientPage.getByRole("heading", {
      name: "Client Request needs your response",
    })).toBeVisible();
    await expect(clientPage.getByText("Atlas has not sent email or SMS", { exact: false }))
      .toBeVisible();
    await expect(clientPage.getByText(REQUEST_TITLE, { exact: true })).toHaveCount(0);
    await expect(clientPage.getByText(REQUEST_INSTRUCTIONS, { exact: true })).toHaveCount(0);
    await clientPage.getByRole("button", { name: "Mark read" }).click();
    await expect(clientPage.getByText("Read", { exact: true })).toBeVisible();
    await clientPage.getByRole("button", { name: "Open source" }).click();
    await expect(clientPage).toHaveURL(clientRequestPath!);
    await expect(clientPage.getByRole("heading", { level: 1, name: "Client Request" })).toBeVisible();
    await expect(clientPage.getByText(REQUEST_INSTRUCTIONS, { exact: true })).toBeVisible();
    await clientPage.getByLabel("Response outcome").selectOption("approved");
    await clientPage.getByLabel("Response note (optional)").fill(RESPONSE_NOTE);
    const responsePost = clientPage.waitForResponse((response) =>
      response.request().method() === "POST" && response.url().includes("/client-requests/"));
    await clientPage.getByRole("button", { name: "Record response" }).click();
    expect((await responsePost).ok()).toBe(true);
    await expect(clientPage.getByText("received", { exact: true }).first()).toBeVisible();
    await expect(clientPage.getByText(RESPONSE_NOTE, { exact: true })).toBeVisible();
    await expect(clientPage.getByRole("button", { name: "Resolve request" })).toHaveCount(0);
    await clientPage.goto("/client-home");
    await expect(clientPage.getByText("Your response is ready for 304 review."))
      .toBeVisible();
    await expect(clientPage.getByRole("link", { name: "Open Request history" }))
      .toHaveAttribute("href", clientRequestPath!);
    await clientPage.goto("/notifications");
    await expect(clientPage.getByRole("heading", { name: "No current notifications" }))
      .toBeVisible();

    await providerPage.goto("/managed-portfolio");
    const reviewSection = providerPage.locator("section").filter({
      has: providerPage.getByRole("heading", { name: "Human Review Required", exact: true }),
    });
    const reviewRequest = reviewSection.getByRole("listitem").filter({ hasText: REQUEST_TITLE });
    await expect(reviewRequest).toBeVisible();
    await expect(reviewRequest).toContainText("304 responsible");
    await expect(waitingSection.getByText(REQUEST_TITLE, { exact: true })).toHaveCount(0);
    await providerPage.goto("/notifications");
    await expect(providerPage.getByRole("heading", { name: "Client response received" }))
      .toBeVisible();
    await expect(providerPage.getByText(REQUEST_TITLE, { exact: true })).toHaveCount(0);
    await expect(providerPage.getByText(RESPONSE_NOTE, { exact: true })).toHaveCount(0);
    await providerPage.getByRole("button", { name: "Open source" }).click();
    await expect(providerPage).toHaveURL(/\/client-requests\/msp1_[0-9a-f]{64}$/u);
    const providerResolvedPath = new URL(providerPage.url()).pathname;
    await expect(providerPage.getByText(RESPONSE_NOTE, { exact: true })).toBeVisible();
    const resolvePost = providerPage.waitForResponse((response) =>
      response.request().method() === "POST" && response.url().includes("/client-requests/"));
    await providerPage.getByRole("button", { name: "Resolve request" }).click();
    expect((await resolvePost).ok()).toBe(true);
    await expect(providerPage.getByText("resolved", { exact: true }).first()).toBeVisible();
    await expect(providerPage.getByText("This Client Request is complete. Its recorded evidence is read-only."))
      .toBeVisible();
    await providerPage.goto("/notifications");
    await expect(providerPage.getByRole("heading", { name: "No current notifications" }))
      .toBeVisible();
    await clientPage.goto("/client-home");
    const completedRequest = clientPage.locator("article").filter({
      hasText: "A Client Request was completed.",
    });
    await expect(completedRequest).toBeVisible();
    await expect(completedRequest.getByRole("link", { name: "View Request history" }))
      .toHaveAttribute("href", clientRequestPath!);

    await providerPage.getByRole("region", { name: "Selected organization" })
      .getByRole("button", { name: "Return to provider workspace" }).click();
    await expect(providerPage).toHaveURL(/\/managed-clients$/);
    await providerPage.goto("/managed-portfolio");
    await expect(providerPage.getByRole("heading", { name: "Waiting on Client", exact: true }))
      .toBeVisible();
    await expect(providerPage.getByRole("heading", { name: "Human Review Required", exact: true }))
      .toBeVisible();
    await expect(providerPage.getByText(REQUEST_TITLE, { exact: true })).toHaveCount(0);

    await providerPage.goto("/organizations/select");
    await providerPage.getByLabel("Organization").selectOption({ label: MANAGED_CLIENT.name });
    await providerPage.getByRole("button", { name: "Continue" }).click();
    await expect(providerPage).toHaveURL(/\/dashboard$/);
    await providerPage.goto(providerResolvedPath);
    await expect(providerPage.getByText("resolved", { exact: true }).first()).toBeVisible();

    await clientPage.goto("/managed-clients");
    const relationship = clientPage.locator("article").filter({ hasText: PROVIDER.name });
    await expect(relationship).toContainText("active");
    await relationship.getByRole("button", { name: "Revoke managed access" }).click();
    await expect(relationship).toContainText("revoked");

    await providerPage.goto(providerResolvedPath);
    await expect(providerPage).toHaveURL(/\/organizations\/select$/);
    const staleSelector = providerPage.getByLabel("Organization");
    await expect(staleSelector).toContainText(PROVIDER.name);
    await expect(staleSelector).not.toContainText(MANAGED_CLIENT.name);
    expect(await providerPage.locator("body").innerText()).not.toMatch(RAW_UUID);
  } finally {
    await closeContext(clientContext);
    await closeContext(unassignedContext);
    await closeContext(redactedContext);
    await closeContext(providerContext);
  }
});

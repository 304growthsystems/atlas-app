import { spawnSync } from "node:child_process";
import { expect, test } from "@playwright/test";

const OWNER_EMAIL = process.env.PLAYWRIGHT_LOCAL_OWNER_EMAIL ?? "owner@example.com";
const OWNER_PASSWORD = process.env.PLAYWRIGHT_LOCAL_OWNER_PASSWORD ?? "AtlasDev123!";
const PRIMARY_ORGANIZATION_NAME = process.env.PLAYWRIGHT_LOCAL_OWNER_ORGANIZATION ?? "304 Growth Systems";
const GENERAL_ORGANIZATION_NAME = "General Client Operations Browser";
const GENERAL_ORGANIZATION_ID = "fcd00000-0000-4000-8000-000000000001";
const GENERAL_MEMBERSHIP_ID = "fce00000-0000-4000-8000-000000000001";
const GENERAL_CLIENT_ID = "fcf00000-0000-4000-8000-000000000001";
const GENERAL_CLIENT_NAME = "Core Only Client";
const GENERAL_SERVICE_ID = "fcf10000-0000-4000-8000-000000000001";
const GENERAL_SERVICE_NAME = "Growth Advisory";
const GENERAL_ADDITIONAL_SERVICE_ID = "fcf10000-0000-4000-8000-000000000002";
const GENERAL_ADDITIONAL_SERVICE_NAME = "Website Optimization";

function runSql(sql: string): string {
  const result = spawnSync("docker", [
    "exec", "-i", "supabase_db_atlas-app", "psql", "-U", "postgres",
    "-d", "postgres", "-v", "ON_ERROR_STOP=1", "-Atq",
  ], { input: sql, encoding: "utf8", windowsHide: true });
  if (result.status !== 0) {
    throw new Error(`Direct Mail entitlement fixture failed: ${result.stderr || result.stdout}`);
  }
  return result.stdout.trim();
}

const cleanupSql = `
  begin;
  set local session_replication_role=replica;
  update public.profiles as profile
  set active_organization_id=primary_organization.id
  from public.organizations as primary_organization
  join auth.users as actor on actor.email='${OWNER_EMAIL}'
  where profile.id=actor.id
    and primary_organization.name='${PRIMARY_ORGANIZATION_NAME}';
  delete from public.general_sales_won_client_linkages
  where organization_id='${GENERAL_ORGANIZATION_ID}'::uuid;
  delete from public.general_sales_opportunity_operations
  where organization_id='${GENERAL_ORGANIZATION_ID}'::uuid;
  delete from public.general_sales_opportunity_events
  where organization_id='${GENERAL_ORGANIZATION_ID}'::uuid;
  delete from public.general_sales_opportunity_service_interests
  where organization_id='${GENERAL_ORGANIZATION_ID}'::uuid;
  delete from public.general_sales_opportunities
  where organization_id='${GENERAL_ORGANIZATION_ID}'::uuid;
  delete from public.service_definitions
  where id in (
    '${GENERAL_SERVICE_ID}'::uuid,
    '${GENERAL_ADDITIONAL_SERVICE_ID}'::uuid
  );
  delete from public.clients
  where id='${GENERAL_CLIENT_ID}'::uuid;
  delete from public.organization_memberships
  where id='${GENERAL_MEMBERSHIP_ID}'::uuid;
  delete from public.organization_direct_mail_entitlements
  where organization_id='${GENERAL_ORGANIZATION_ID}'::uuid;
  delete from public.organization_client_operations_entitlements
  where organization_id='${GENERAL_ORGANIZATION_ID}'::uuid;
  delete from public.organizations
  where id='${GENERAL_ORGANIZATION_ID}'::uuid;
  commit;
`;

test.beforeAll(() => {
  runSql(cleanupSql);
  runSql(`
    do $fixture$
    declare
      v_owner_id uuid;
    begin
      select id into strict v_owner_id from auth.users where email='${OWNER_EMAIL}';
      insert into public.organizations(
        id, name, timezone, timezone_confirmed, status
      ) values (
        '${GENERAL_ORGANIZATION_ID}'::uuid,
        '${GENERAL_ORGANIZATION_NAME}',
        'America/New_York', true, 'active'
      );
      insert into public.organization_memberships(
        id, organization_id, user_id, role, status
      ) values (
        '${GENERAL_MEMBERSHIP_ID}'::uuid,
        '${GENERAL_ORGANIZATION_ID}'::uuid,
        v_owner_id, 'owner', 'active'
      );
      update public.organization_client_operations_entitlements
      set enabled=false
      where organization_id='${GENERAL_ORGANIZATION_ID}'::uuid;
      insert into public.clients(
        id, organization_id, name, normalized_name, status,
        primary_account_owner_membership_id
      ) values (
        '${GENERAL_CLIENT_ID}'::uuid,
        '${GENERAL_ORGANIZATION_ID}'::uuid,
        '${GENERAL_CLIENT_NAME}', 'core only client', 'active',
        '${GENERAL_MEMBERSHIP_ID}'::uuid
      );
      insert into public.service_definitions(
        id, organization_id, code, name, description, status
      ) values (
        '${GENERAL_SERVICE_ID}'::uuid,
        '${GENERAL_ORGANIZATION_ID}'::uuid,
        'growth_advisory', '${GENERAL_SERVICE_NAME}',
        'General sales browser acceptance Service.', 'active'
      ), (
        '${GENERAL_ADDITIONAL_SERVICE_ID}'::uuid,
        '${GENERAL_ORGANIZATION_ID}'::uuid,
        'website_optimization', '${GENERAL_ADDITIONAL_SERVICE_NAME}',
        'Additional general sales browser acceptance Service.', 'active'
      );
    end
    $fixture$;
  `);
  expect(runSql(`
    select count(*) from public.organization_direct_mail_entitlements
    where organization_id='${GENERAL_ORGANIZATION_ID}'::uuid;
  `)).toBe("0");
});

test.afterAll(() => {
  runSql(cleanupSql);
});

test("selected Organization controls private Direct Mail discovery and routes", async ({ page }) => {
  await page.goto("/login");
  await page.getByLabel("Email").fill(OWNER_EMAIL);
  await page.getByLabel("Password").fill(OWNER_PASSWORD);
  await page.getByRole("button", { name: "Sign in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/, { timeout: 30_000 });

  let primaryNavigation = page.getByRole("navigation", { name: "Primary navigation" });
  await expect(primaryNavigation.getByRole("link", { name: "Campaigns" })).toBeVisible();
  await expect(page.getByText("Campaign Operating System")).toBeVisible();

  await page.getByRole("link", { name: "Switch organization" }).click();
  await expect(page).toHaveURL(/\/organizations\/select$/);
  await page.getByLabel("Organization").selectOption({ label: GENERAL_ORGANIZATION_NAME });
  await page.getByRole("button", { name: "Continue" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);
  await expect(page.getByRole("region", { name: "Selected organization" }))
    .toContainText(GENERAL_ORGANIZATION_NAME);

  const generalNavigation = page.getByRole("navigation", { name: "Primary navigation" });
  for (const label of ["Campaigns", "Advertisers", "Sales Pipeline", "Artwork", "Payments", "Reports"]) {
    await expect(generalNavigation.getByRole("link", { name: label, exact: true })).toHaveCount(0);
  }
  for (const label of ["Home", "Clients", "Sales Opportunities", "Tasks"]) {
    await expect(generalNavigation.getByRole("link", { name: label, exact: true })).toBeVisible();
  }
  for (const label of ["Service Reports", "Services"]) {
    await expect(generalNavigation.getByRole("link", { name: label, exact: true })).toHaveCount(0);
  }
  await expect(page.getByText("Operations Workspace")).toBeVisible();
  await expect(page.getByText("Workflow Attention")).toHaveCount(0);

  await page.goto("/clients");
  await expect(page.getByRole("heading", { level: 1, name: "Clients" })).toBeVisible();
  await expect(page.getByText(GENERAL_CLIENT_NAME)).toBeVisible();
  await page.getByRole("link", { name: `Open ${GENERAL_CLIENT_NAME}` }).click();
  await expect(page.getByRole("heading", { level: 1, name: GENERAL_CLIENT_NAME })).toBeVisible();
  await expect(page.getByText("Client Core relationship facts")).toBeVisible();
  await expect(page.getByRole("heading", { name: "Contacts" })).toBeVisible();
  await expect(page.getByRole("heading", { name: "Locations" })).toBeVisible();
  await expect(page.getByRole("heading", { name: "Services" })).toHaveCount(0);
  await expect(page.getByRole("link", { name: "Guide Service onboarding" })).toHaveCount(0);

  await generalNavigation.getByRole("link", { name: "Sales Opportunities" }).click();
  await expect(page).toHaveURL(/\/sales-opportunities$/);
  await expect(page.getByRole("heading", { level: 1, name: /Every open deal/i })).toBeVisible();

  const createForm = page.getByRole("heading", { name: "Create an Opportunity" }).locator("..");
  await createForm.getByLabel("Opportunity title").fill("Core Client Expansion");
  await createForm.getByLabel("Existing Client (optional)").selectOption({ label: GENERAL_CLIENT_NAME });
  await createForm.getByLabel("Sales owner").selectOption({ index: 1 });
  await createForm.getByLabel("Next action").fill("Run discovery workshop");
  await createForm.getByLabel("Due date and time (UTC)").fill("2099-08-25T14:00");
  await createForm.getByLabel("Primary Service interest (optional)").selectOption({ label: GENERAL_SERVICE_NAME });
  await createForm.getByLabel("Additional Service interests").selectOption({ label: GENERAL_ADDITIONAL_SERVICE_NAME });
  await createForm.getByLabel("Estimated value (minor units)").fill("250000");
  await createForm.getByLabel("Currency").fill("USD");
  await createForm.getByRole("button", { name: "Create Opportunity" }).click();
  await expect(createForm.getByRole("status")).toHaveText("Opportunity saved.");

  const clientOpportunity = page.getByRole("listitem").filter({ hasText: "Core Client Expansion" });
  await expect(clientOpportunity).toContainText(GENERAL_CLIENT_NAME);
  await expect(clientOpportunity).toContainText(GENERAL_SERVICE_NAME);
  await expect(clientOpportunity).toContainText("USD 250000 minor units");

  for (const [stage, nextAction] of [
    ["qualified", "Prepare the proposal"],
    ["proposal", "Present commercial terms"],
    ["decision", "Confirm the decision"],
  ] as const) {
    await clientOpportunity.getByLabel("Stage").selectOption(stage);
    await clientOpportunity.getByLabel("Owner").selectOption({ index: 1 });
    await clientOpportunity.getByLabel("Next action").fill(nextAction);
    await clientOpportunity.getByLabel("Due date and time (UTC)").fill("2099-08-26T15:00");
    await clientOpportunity.getByRole("button", { name: "Advance Opportunity" }).click();
    await expect(clientOpportunity.getByRole("status")).toHaveText("Opportunity updated.");
    await expect(clientOpportunity).toContainText(stage, { ignoreCase: true });
  }
  await clientOpportunity.getByRole("link", {
    name: "Review customer and complete sale",
  }).click();
  await page.getByRole("button", { name: "Confirm customer and mark Won" }).click();
  await expect.poll(() => runSql(`
    select stage::text from public.general_sales_opportunities
    where organization_id='${GENERAL_ORGANIZATION_ID}'::uuid
      and title='Core Client Expansion';
  `)).toBe("won");
  await page.goto("/sales-opportunities");
  const wonOpportunity = page.getByRole("listitem").filter({ hasText: "Core Client Expansion" });
  await expect(wonOpportunity).toContainText("Terminal history is read-only");
  await expect(wonOpportunity).toContainText("won", { ignoreCase: true });

  await createForm.getByLabel("Opportunity title").fill("Fictional Prospect Review");
  await createForm.getByLabel("Prospect name (required without Client)").fill("Fictional Prospect LLC");
  await createForm.getByLabel("Sales owner").selectOption({ index: 1 });
  await createForm.getByLabel("Next action").fill("Qualify the request");
  await createForm.getByLabel("Due date and time (UTC)").fill("2099-08-27T16:00");
  await createForm.getByRole("button", { name: "Create Opportunity" }).click();
  await expect(createForm.getByRole("status")).toHaveText("Opportunity saved.");
  const prospectOpportunity = page.getByRole("listitem").filter({ hasText: "Fictional Prospect Review" });
  await prospectOpportunity.getByLabel("Stage").selectOption("lost");
  await prospectOpportunity.getByLabel("Owner").selectOption({ index: 1 });
  await prospectOpportunity.getByRole("button", { name: "Advance Opportunity" }).click();
  await expect(prospectOpportunity).toContainText("Terminal history is read-only");
  await expect(prospectOpportunity).toContainText("lost", { ignoreCase: true });

  expect(runSql(`
    select count(*) from public.opportunities
    where organization_id='${GENERAL_ORGANIZATION_ID}'::uuid;
  `)).toBe("0");
  expect(runSql(`
    select count(*) || ':' || count(*) filter (where stage='won') || ':' ||
      count(*) filter (where stage='lost')
    from public.general_sales_opportunities
    where organization_id='${GENERAL_ORGANIZATION_ID}'::uuid;
  `)).toBe("2:1:1");
  expect(runSql(`
    select count(*) || ':' || count(*) filter (where interest.is_primary)
    from public.general_sales_opportunity_service_interests interest
    join public.general_sales_opportunities opportunity
      on opportunity.organization_id=interest.organization_id
      and opportunity.id=interest.opportunity_id
    where opportunity.organization_id='${GENERAL_ORGANIZATION_ID}'::uuid
      and opportunity.title='Core Client Expansion';
  `)).toBe("2:1");

  for (const path of [
    "/campaigns", "/artwork", "/payments", "/services",
    `/clients/${GENERAL_CLIENT_ID}/onboarding`,
  ]) {
    await page.goto(path);
    await expect(page.getByText("This page could not be found.")).toBeVisible();
    await expect(page.locator("header")).toHaveCount(0);
  }

  await page.goto("/organizations/select");
  await page.getByLabel("Organization").selectOption({ label: PRIMARY_ORGANIZATION_NAME });
  await page.getByRole("button", { name: "Continue" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);
  primaryNavigation = page.getByRole("navigation", { name: "Primary navigation" });
  await expect(primaryNavigation.getByRole("link", { name: "Campaigns" })).toBeVisible();
  const campaignResponse = await page.goto("/campaigns");
  expect(campaignResponse?.status()).toBe(200);
  await expect(page.locator("header").getByRole("heading", { name: "Campaigns" })).toBeVisible();
});

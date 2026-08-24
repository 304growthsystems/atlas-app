import { spawnSync } from "node:child_process";
import { expect, test } from "@playwright/test";

const OWNER_EMAIL = "owner@example.com";
const OWNER_PASSWORD = "AtlasDev123!";
const PRIMARY_ORGANIZATION_NAME = "304 Growth Systems";
const GENERAL_ORGANIZATION_NAME = "General Client Operations Browser";
const GENERAL_ORGANIZATION_ID = "fcd00000-0000-4000-8000-000000000001";
const GENERAL_MEMBERSHIP_ID = "fce00000-0000-4000-8000-000000000001";
const GENERAL_CLIENT_ID = "fcf00000-0000-4000-8000-000000000001";
const GENERAL_CLIENT_NAME = "Core Only Client";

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
  update public.profiles as profile
  set active_organization_id=primary_organization.id
  from public.organizations as primary_organization
  join auth.users as actor on actor.email='${OWNER_EMAIL}'
  where profile.id=actor.id
    and primary_organization.name='${PRIMARY_ORGANIZATION_NAME}';
  delete from public.clients
  where id='${GENERAL_CLIENT_ID}'::uuid;
  delete from public.organization_memberships
  where id='${GENERAL_MEMBERSHIP_ID}'::uuid;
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
  for (const label of ["Home", "Clients", "Tasks"]) {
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

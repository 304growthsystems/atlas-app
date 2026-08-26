import { spawnSync } from "node:child_process";
import { expect, test } from "@playwright/test";

const OWNER_EMAIL = process.env.PLAYWRIGHT_LOCAL_OWNER_EMAIL ?? "owner@example.com";
const OWNER_PASSWORD = process.env.PLAYWRIGHT_LOCAL_OWNER_PASSWORD ?? "AtlasDev123!";
const PRIMARY_ORGANIZATION_NAME = process.env.PLAYWRIGHT_LOCAL_OWNER_ORGANIZATION ?? "304 Growth Systems";
const SECONDARY_ORGANIZATION_NAME = "Membership Boundary Browser";
const SECONDARY_ORGANIZATION_ID = "fc900000-0000-4000-8000-000000000001";
const SECONDARY_MEMBERSHIP_ID = "fca00000-0000-4000-8000-000000000001";
let primaryOrganizationId = "";
let primaryMembershipId = "";

function runSql(sql: string): string {
  const result = spawnSync("docker", [
    "exec", "-i", "supabase_db_atlas-app", "psql", "-U", "postgres",
    "-d", "postgres", "-v", "ON_ERROR_STOP=1", "-Atq",
  ], { input: sql, encoding: "utf8", windowsHide: true });
  if (result.status !== 0) {
    throw new Error(`Membership boundary fixture failed: ${result.stderr || result.stdout}`);
  }
  return result.stdout.trim();
}

const cleanupSql = `
  begin;
  update public.profiles as profile
  set active_organization_id = primary_organization.id
  from public.organizations as primary_organization
  join auth.users as actor on actor.email='${OWNER_EMAIL}'
  where profile.id=actor.id
    and primary_organization.name='${PRIMARY_ORGANIZATION_NAME}';
  delete from public.organization_memberships
  where id='${SECONDARY_MEMBERSHIP_ID}'::uuid;
  delete from public.organizations
  where id='${SECONDARY_ORGANIZATION_ID}'::uuid;
  commit;
`;

test.beforeAll(() => {
  runSql(cleanupSql);
  [primaryOrganizationId, primaryMembershipId] = runSql(`
    select organization.id::text || '|' || membership.id::text
    from auth.users as actor
    join public.organization_memberships as membership
      on membership.user_id=actor.id and membership.status='active'
    join public.organizations as organization
      on organization.id=membership.organization_id
      and organization.name='${PRIMARY_ORGANIZATION_NAME}'
    where actor.email='${OWNER_EMAIL}';
  `).split("|");
  if (!primaryOrganizationId || !primaryMembershipId) {
    throw new Error("Primary Membership boundary fixture is unavailable");
  }
  runSql(`
    do $fixture$
    declare
      v_owner_id uuid;
    begin
      select id into strict v_owner_id from auth.users where email='${OWNER_EMAIL}';
      insert into public.organizations(
        id, name, timezone, timezone_confirmed, status
      ) values(
        '${SECONDARY_ORGANIZATION_ID}'::uuid,
        '${SECONDARY_ORGANIZATION_NAME}',
        'America/New_York', true, 'active'
      );
      insert into public.organization_memberships(
        id, organization_id, user_id, role, status
      ) values(
        '${SECONDARY_MEMBERSHIP_ID}'::uuid,
        '${SECONDARY_ORGANIZATION_ID}'::uuid,
        v_owner_id, 'owner', 'active'
      );
    end
    $fixture$;
  `);
});

test.afterAll(() => {
  runSql(cleanupSql);
});

test("switches selected Organization through opaque self choices", async ({ page }) => {
  await page.goto("/login");
  await page.getByLabel("Email").fill(OWNER_EMAIL);
  await page.getByLabel("Password").fill(OWNER_PASSWORD);
  await page.getByRole("button", { name: "Sign in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);

  const selectedOrganization = page.getByRole("region", { name: "Selected organization" });
  await expect(selectedOrganization).toContainText(PRIMARY_ORGANIZATION_NAME);
  await selectedOrganization.getByRole("link", { name: "Switch organization" }).click();
  await expect(page).toHaveURL(/\/organizations\/select$/);
  const selector = page.getByLabel("Organization");
  await expect(selector).toContainText(PRIMARY_ORGANIZATION_NAME);
  await expect(selector).toContainText(SECONDARY_ORGANIZATION_NAME);
  const values = await selector.locator("option:not([disabled])").evaluateAll(
    (options) => options.map((option) => (option as HTMLOptionElement).value),
  );
  expect(values).toHaveLength(2);
  expect(values.every((value) => /^org1_[0-9a-f]{64}$/.test(value))).toBe(true);
  const initialMarkup = await page.content();
  expect(initialMarkup).not.toContain(primaryOrganizationId);
  expect(initialMarkup).not.toContain(primaryMembershipId);
  expect(initialMarkup).not.toContain(SECONDARY_ORGANIZATION_ID);
  expect(initialMarkup).not.toContain(SECONDARY_MEMBERSHIP_ID);

  await selector.selectOption({ label: SECONDARY_ORGANIZATION_NAME });
  await page.getByRole("button", { name: "Continue" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);
  await expect(page.getByRole("region", { name: "Selected organization" }))
    .toContainText(SECONDARY_ORGANIZATION_NAME);
  const selectedMarkup = await page.content();
  expect(selectedMarkup).not.toContain(primaryOrganizationId);
  expect(selectedMarkup).not.toContain(primaryMembershipId);
  expect(selectedMarkup).not.toContain(SECONDARY_ORGANIZATION_ID);
  expect(selectedMarkup).not.toContain(SECONDARY_MEMBERSHIP_ID);
  expect(runSql(`
    select organization.name
    from public.profiles as profile
    join auth.users as actor on actor.id=profile.id
    join public.organizations as organization
      on organization.id=profile.active_organization_id
    where actor.email='${OWNER_EMAIL}';
  `)).toBe(SECONDARY_ORGANIZATION_NAME);

  await page.getByRole("region", { name: "Selected organization" })
    .getByRole("link", { name: "Switch organization" })
    .click();
  await expect(page).toHaveURL(/\/organizations\/select$/);
  await page.getByLabel("Organization").selectOption({ label: PRIMARY_ORGANIZATION_NAME });
  await page.getByRole("button", { name: "Continue" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);
  await expect(page.getByRole("region", { name: "Selected organization" }))
    .toContainText(PRIMARY_ORGANIZATION_NAME);
  expect(runSql(`
    select organization.name
    from public.profiles as profile
    join auth.users as actor on actor.id=profile.id
    join public.organizations as organization
      on organization.id=profile.active_organization_id
    where actor.email='${OWNER_EMAIL}';
  `)).toBe(PRIMARY_ORGANIZATION_NAME);
});

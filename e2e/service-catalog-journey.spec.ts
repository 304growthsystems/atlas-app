import { spawnSync } from "node:child_process";
import { expect, test } from "@playwright/test";

const OWNER_EMAIL = process.env.PLAYWRIGHT_LOCAL_OWNER_EMAIL ?? "owner@example.com";
const OWNER_PASSWORD = process.env.PLAYWRIGHT_LOCAL_OWNER_PASSWORD ?? "AtlasDev123!";
const ORGANIZATION_NAME = process.env.PLAYWRIGHT_LOCAL_OWNER_ORGANIZATION ?? "304 Growth Systems";
const CLIENT_ID = "fd400000-0000-4000-8000-000000000001";
const CLIENT_NAME = "Catalog Browser Client";
const SERVICE_CODE = "catalog_browser_care";
const SERVICE_NAME = "Catalog Browser Care";
const UPDATED_SERVICE_NAME = "Catalog Browser Care Plus";
const ZERO_UUID = "00000000-0000-0000-0000-000000000000";
let createdDefinitionId = "";
let createdClientServiceId = "";

function runSql(sql: string): string {
  const result = spawnSync("docker", [
    "exec", "-i", "supabase_db_atlas-app", "psql", "-U", "postgres",
    "-d", "postgres", "-v", "ON_ERROR_STOP=1", "-Atq",
  ], { input: sql, encoding: "utf8", windowsHide: true });
  if (result.status !== 0) {
    throw new Error(`Service Catalog browser fixture failed: ${result.stderr || result.stdout}`);
  }
  return result.stdout.trim();
}

const cleanupSql = `
  begin;
  set local session_replication_role = replica;
  delete from public.client_service_events
  where client_service_id in (
    select service.id from public.client_services as service
    join public.service_definitions as definition
      on definition.id=service.service_definition_id
      and definition.organization_id=service.organization_id
    where service.client_id='${CLIENT_ID}'::uuid
      and definition.code='${SERVICE_CODE}'
      and exists (
        select 1 from public.organizations as organization
        join public.organization_memberships as membership
          on membership.organization_id=organization.id
          and membership.role='owner'
          and membership.status='active'
        join auth.users as actor
          on actor.id=membership.user_id and actor.email='${OWNER_EMAIL}'
        where organization.id=service.organization_id
          and organization.name='${ORGANIZATION_NAME}'
      )
  );
  delete from public.client_service_operations
  where client_service_id in (
    select service.id from public.client_services as service
    join public.service_definitions as definition
      on definition.id=service.service_definition_id
      and definition.organization_id=service.organization_id
    where service.client_id='${CLIENT_ID}'::uuid
      and definition.code='${SERVICE_CODE}'
      and exists (
        select 1 from public.organizations as organization
        join public.organization_memberships as membership
          on membership.organization_id=organization.id
          and membership.role='owner'
          and membership.status='active'
        join auth.users as actor
          on actor.id=membership.user_id and actor.email='${OWNER_EMAIL}'
        where organization.id=service.organization_id
          and organization.name='${ORGANIZATION_NAME}'
      )
  );
  delete from public.client_services as service
  using public.organizations as organization
  where service.organization_id=organization.id
    and service.client_id='${CLIENT_ID}'::uuid
    and organization.name='${ORGANIZATION_NAME}';
  delete from public.service_definition_events
  where service_definition_id in (
    select definition.id from public.service_definitions as definition
    join public.organizations as organization
      on organization.id=definition.organization_id
    where definition.code='${SERVICE_CODE}'
      and organization.name='${ORGANIZATION_NAME}'
  );
  delete from public.service_definition_operations
  where service_definition_id in (
    select definition.id from public.service_definitions as definition
    join public.organizations as organization
      on organization.id=definition.organization_id
    where definition.code='${SERVICE_CODE}'
      and organization.name='${ORGANIZATION_NAME}'
  );
  delete from public.service_definitions as definition
  using public.organizations as organization
  where definition.organization_id=organization.id
    and definition.code='${SERVICE_CODE}'
    and organization.name='${ORGANIZATION_NAME}';
  delete from public.clients as client
  using public.organizations as organization
  where client.organization_id=organization.id
    and client.id='${CLIENT_ID}'::uuid
    and organization.name='${ORGANIZATION_NAME}';
  commit;
`;

test.beforeAll(() => {
  runSql(cleanupSql);
  runSql(`
    insert into public.clients(
      id,organization_id,name,normalized_name,status,
      primary_account_owner_membership_id
    )
    select
      '${CLIENT_ID}'::uuid,organization.id,'${CLIENT_NAME}',
      'catalog browser client','active',membership.id
    from public.organizations as organization
    join public.organization_memberships as membership
      on membership.organization_id=organization.id
      and membership.role='owner'
      and membership.status='active'
    join auth.users as actor
      on actor.id=membership.user_id and actor.email='${OWNER_EMAIL}'
    where organization.name='${ORGANIZATION_NAME}'
      and organization.status='active';
  `);
});

test.afterAll(() => {
  runSql(cleanupSql);
  const definitionId = createdDefinitionId || ZERO_UUID;
  const clientServiceId = createdClientServiceId || ZERO_UUID;
  const residue = runSql(`
    select pg_catalog.concat_ws('|',
      (select count(*) from public.clients where id='${CLIENT_ID}'::uuid),
      (select count(*) from public.service_definitions where id='${definitionId}'::uuid),
      (select count(*) from public.service_definition_events where service_definition_id='${definitionId}'::uuid),
      (select count(*) from public.service_definition_operations where service_definition_id='${definitionId}'::uuid),
      (select count(*) from public.client_services where id='${clientServiceId}'::uuid),
      (select count(*) from public.client_service_events where client_service_id='${clientServiceId}'::uuid),
      (select count(*) from public.client_service_operations where client_service_id='${clientServiceId}'::uuid)
    );
  `);
  if (residue !== "0|0|0|0|0|0|0") {
    throw new Error(`Service Catalog browser cleanup left residue: ${residue}`);
  }
});

test("creates an offerable Service and assigns it through Client operations", async ({ page }) => {
  test.setTimeout(120_000);
  await page.goto("/login");
  await page.getByLabel("Email").fill(OWNER_EMAIL);
  await page.getByLabel("Password").fill(OWNER_PASSWORD);
  await page.getByRole("button", { name: "Sign in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);

  await page.getByRole("navigation", { name: "Primary navigation" })
    .getByRole("link", { name: "Services" }).click();
  await expect(page.getByRole("heading", { level: 1, name: "Service Catalog" })).toBeVisible();
  await page.getByText("Add a Service").click();
  await page.getByLabel("Service name").fill(SERVICE_NAME);
  await page.getByLabel(/^Service key/).fill(SERVICE_CODE);
  await page.getByLabel("Description").fill("Managed care created through the Service Catalog.");
  await page.getByRole("button", { name: "Create draft Service" }).click();
  await expect(page.getByRole("status")).toContainText("Service saved.");

  await page.getByRole("link", { name: "Draft" }).click();
  const draftCard = page.locator("article").filter({ hasText: SERVICE_NAME });
  await expect(draftCard).toBeVisible();
  const privateDefinitionId = runSql(`
    select definition.id
    from public.service_definitions as definition
    join public.organizations as organization
      on organization.id=definition.organization_id
    where organization.name='${ORGANIZATION_NAME}'
      and definition.code='${SERVICE_CODE}';
  `);
  createdDefinitionId = privateDefinitionId;
  expect(privateDefinitionId).toMatch(/^[0-9a-f-]{36}$/);
  expect(await page.content()).not.toContain(privateDefinitionId);

  await draftCard.getByText("Edit Service details").click();
  await draftCard.getByLabel("Service name").fill(UPDATED_SERVICE_NAME);
  await draftCard.getByRole("button", { name: "Save Service details" }).click();
  await expect(page.getByRole("heading", { level: 2, name: UPDATED_SERVICE_NAME })).toBeVisible();
  await page.getByRole("button", { name: "Activate Service" }).click();
  await expect.poll(() => runSql(`
    select status from public.service_definitions where id='${privateDefinitionId}'::uuid;
  `)).toBe("active");

  await page.getByRole("link", { name: "Active" }).click();
  const activeCard = page.locator("article").filter({ hasText: UPDATED_SERVICE_NAME });
  await expect(activeCard.getByText("active", { exact: true })).toBeVisible();
  expect(await page.content()).not.toContain(privateDefinitionId);
  await activeCard.getByRole("link", { name: "Assign from Clients" }).click();

  await page.getByRole("link", { name: `Open ${CLIENT_NAME}` }).click();
  await page.getByText("Add Service", { exact: true }).click();
  await page.getByLabel("Active Service Definition").selectOption({ label: UPDATED_SERVICE_NAME });
  await page.getByRole("button", { name: "Add Draft Service" }).click();
  await expect.poll(() => runSql(`
    select pg_catalog.count(*)::text
    from public.client_services as service
    join public.service_definitions as definition
      on definition.id=service.service_definition_id
      and definition.organization_id=service.organization_id
    where service.client_id='${CLIENT_ID}'::uuid
      and definition.code='${SERVICE_CODE}'
      and service.status='draft';
  `)).toBe("1");
  createdClientServiceId = runSql(`
    select service.id
    from public.client_services as service
    join public.service_definitions as definition
      on definition.id=service.service_definition_id
      and definition.organization_id=service.organization_id
    where service.client_id='${CLIENT_ID}'::uuid
      and definition.id='${privateDefinitionId}'::uuid;
  `);
  expect(createdClientServiceId).toMatch(/^[0-9a-f-]{36}$/);
  await expect(page.getByRole("heading", { level: 3, name: UPDATED_SERVICE_NAME })).toBeVisible();
  expect(await page.content()).not.toContain(privateDefinitionId);

  expect(runSql(`
    select pg_catalog.concat_ws('|',
      (select count(*) from public.service_definitions where id='${privateDefinitionId}'::uuid),
      (select count(*) from public.service_definition_events where service_definition_id='${privateDefinitionId}'::uuid),
      (select count(*) from public.service_definition_operations where service_definition_id='${privateDefinitionId}'::uuid),
      (select count(*) from public.client_services where client_id='${CLIENT_ID}'::uuid),
      (select count(*) from public.client_service_events where client_service_id in (select id from public.client_services where client_id='${CLIENT_ID}'::uuid)),
      (select count(*) from public.client_service_operations where client_service_id in (select id from public.client_services where client_id='${CLIENT_ID}'::uuid))
    );
  `)).toBe("1|3|3|1|1|1");
});

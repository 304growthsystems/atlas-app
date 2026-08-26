import { spawnSync } from "node:child_process";
import { expect, test, type Page } from "@playwright/test";

const OWNER_EMAIL = process.env.PLAYWRIGHT_LOCAL_OWNER_EMAIL ?? "owner@example.com";
const OWNER_PASSWORD = process.env.PLAYWRIGHT_LOCAL_OWNER_PASSWORD ?? "AtlasDev123!";
const PRIMARY_ORGANIZATION_NAME = process.env.PLAYWRIGHT_LOCAL_OWNER_ORGANIZATION ?? "304 Growth Systems";
const ORGANIZATION_NAME = "Atlas Guided Onboarding Lab";
const ORGANIZATION_ID = "fcd00000-0000-4000-8000-000000000001";
const MEMBERSHIP_ID = "fce00000-0000-4000-8000-000000000001";
const SERVICE_CODE = "guided_weekly_care";
const SERVICE_NAME = "Guided Weekly Care";
const CLIENT_NAME = "Fictional Guided Client";
const CONTACT_NAME = "Morgan Guide";
const OBLIGATION_CODE = "guided_weekly_review";
const OBLIGATION_TITLE = "Guided Weekly Review";
let primaryOrganizationId = "";
let ownerDisplayName = "";

function runSql(sql: string): string {
  const result = spawnSync("docker", [
    "exec", "-i", "supabase_db_atlas-app", "psql", "-U", "postgres",
    "-d", "postgres", "-v", "ON_ERROR_STOP=1", "-Atq",
  ], { input: sql, encoding: "utf8", windowsHide: true });
  if (result.status !== 0) {
    throw new Error(`Guided onboarding browser fixture failed: ${result.stderr || result.stdout}`);
  }
  return result.stdout.trim();
}

function cleanupFixture(): void {
  runSql(`
    begin;
    set local session_replication_role = replica;
    update public.profiles as profile
    set active_organization_id='${primaryOrganizationId || "00000000-0000-0000-0000-000000000000"}'::uuid
    from auth.users as actor
    where profile.id=actor.id
      and actor.email='${OWNER_EMAIL}'
      and exists (
        select 1 from public.organizations
        where id='${primaryOrganizationId || "00000000-0000-0000-0000-000000000000"}'::uuid
      );
    do $cleanup$
    declare
      relation record;
    begin
      for relation in
        select distinct columns.table_name
        from information_schema.columns as columns
        join information_schema.tables as tables
          on tables.table_schema=columns.table_schema
          and tables.table_name=columns.table_name
          and tables.table_type='BASE TABLE'
        where columns.table_schema='public'
          and columns.column_name='organization_id'
          and columns.table_name<>'organizations'
      loop
        execute pg_catalog.format(
          'delete from public.%I where organization_id=$1',
          relation.table_name
        ) using '${ORGANIZATION_ID}'::uuid;
      end loop;
    end
    $cleanup$;
    delete from public.organizations where id='${ORGANIZATION_ID}'::uuid;
    commit;
    do $verify$
    declare
      relation record;
      residue bigint;
    begin
      for relation in
        select distinct columns.table_name
        from information_schema.columns as columns
        join information_schema.tables as tables
          on tables.table_schema=columns.table_schema
          and tables.table_name=columns.table_name
          and tables.table_type='BASE TABLE'
        where columns.table_schema='public'
          and columns.column_name='organization_id'
      loop
        execute pg_catalog.format(
          'select count(*) from public.%I where organization_id=$1',
          relation.table_name
        ) into residue using '${ORGANIZATION_ID}'::uuid;
        if residue <> 0 then
          raise exception 'GUIDED_ONBOARDING_RESIDUE';
        end if;
      end loop;
    end
    $verify$;
  `);
}

async function signIn(page: Page): Promise<void> {
  await page.goto("/login");
  await page.getByLabel("Email").fill(OWNER_EMAIL);
  await page.getByLabel("Password").fill(OWNER_PASSWORD);
  await page.getByRole("button", { name: "Sign in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);
}

test.beforeAll(() => {
  const primary = runSql(`
    select organization.id::text || '|' || profile.display_name
    from auth.users as actor
    join public.profiles as profile on profile.id=actor.id
    join public.organization_memberships as membership
      on membership.user_id=actor.id
      and membership.status='active'
      and membership.role='owner'
    join public.organizations as organization
      on organization.id=membership.organization_id
      and organization.name='${PRIMARY_ORGANIZATION_NAME}'
      and organization.status='active'
    where actor.email='${OWNER_EMAIL}';
  `).split("|");
  [primaryOrganizationId, ownerDisplayName] = primary;
  if (!primaryOrganizationId || !ownerDisplayName) {
    throw new Error("Guided onboarding primary Owner fixture is unavailable.");
  }
  cleanupFixture();
  runSql(`
    insert into public.organizations(
      id,name,timezone,timezone_confirmed,status
    ) values(
      '${ORGANIZATION_ID}'::uuid,'${ORGANIZATION_NAME}','America/New_York',true,'active'
    );
    insert into public.organization_memberships(
      id,organization_id,user_id,role,status
    )
    select
      '${MEMBERSHIP_ID}'::uuid,'${ORGANIZATION_ID}'::uuid,actor.id,'owner','active'
    from auth.users as actor
    where actor.email='${OWNER_EMAIL}';
  `);
});

test.afterAll(() => {
  cleanupFixture();
});

test("guides a Client from relationship context to visible delivery work", async ({ page }) => {
  test.setTimeout(180_000);
  await signIn(page);

  await page.goto("/organizations/select");
  await page.getByLabel("Organization").selectOption({ label: ORGANIZATION_NAME });
  await page.getByRole("button", { name: "Continue" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);

  await page.goto("/services");
  await page.getByText("Add a Service", { exact: true }).click();
  await page.getByLabel("Service name").fill(SERVICE_NAME);
  await page.getByLabel(/^Service key/).fill(SERVICE_CODE);
  await page.getByLabel("Description").fill("Fictional recurring delivery for guided onboarding validation.");
  await page.getByRole("button", { name: "Create draft Service" }).click();
  await expect(page.getByRole("status")).toContainText("Service saved.");
  await page.getByRole("link", { name: "Draft", exact: true }).click();
  await page.locator("article").filter({ hasText: SERVICE_NAME })
    .getByRole("button", { name: "Activate Service" }).click();

  await page.goto("/clients");
  await page.getByText("New Client", { exact: true }).click();
  await page.getByLabel("Client name").fill(CLIENT_NAME);
  await page.getByLabel("Initial account owner").selectOption({ label: ownerDisplayName });
  await page.getByRole("button", { name: "Create Client" }).click();
  await expect(page.getByRole("heading", { level: 1, name: CLIENT_NAME })).toBeVisible();
  await page.getByRole("link", { name: "Guide Service onboarding" }).click();
  await expect(page.getByText("0 of 5 stages ready", { exact: true })).toBeVisible();

  const relationshipStage = page.locator("section").filter({
    has: page.getByRole("heading", { name: "Record relationship context" }),
  });
  const contactControl = relationshipStage.locator("details").filter({ hasText: "Add Contact" });
  await contactControl.locator("summary").click();
  await contactControl.getByLabel("Name").fill(CONTACT_NAME);
  await contactControl.getByLabel("Email").fill("morgan.guide@example.test");
  await contactControl.getByLabel("Primary Contact").check();
  await contactControl.getByLabel("Service", { exact: true }).check();
  await contactControl.getByRole("button", { name: "Add Contact" }).click();
  await expect(contactControl).toHaveCount(0);

  const locationControl = relationshipStage.locator("details").filter({ hasText: "Add Location" });
  await locationControl.locator("summary").click();
  await locationControl.getByLabel("Address line 1").fill("41 Guide Street");
  await locationControl.getByLabel("City").fill("Morgantown");
  await locationControl.getByLabel("State or region").fill("WV");
  await locationControl.getByLabel("Postal code").fill("26501");
  await locationControl.getByLabel("Primary Location").check();
  await locationControl.getByLabel("Service", { exact: true }).check();
  await locationControl.getByRole("button", { name: "Add Location" }).click();
  await expect(page.getByText("1 of 5 stages ready", { exact: true })).toBeVisible();

  const selectionStage = page.locator("section").filter({
    has: page.getByRole("heading", { name: "Select the Services to deliver" }),
  });
  await selectionStage.locator("summary").filter({ hasText: "Add Service" }).click();
  await selectionStage.getByLabel("Active Service Definition").selectOption({ label: SERVICE_NAME });
  await selectionStage.getByRole("button", { name: "Add Draft Service" }).click();
  await expect(page.getByText("2 of 5 stages ready", { exact: true })).toBeVisible();

  const ownershipStage = page.locator("section").filter({
    has: page.getByRole("heading", { name: "Assign ownership and activate" }),
  });
  await ownershipStage.getByLabel("Primary Service owner").selectOption({ label: ownerDisplayName });
  await ownershipStage.getByRole("button", { name: "Update Service owner" }).click();
  await expect(ownershipStage.getByRole("status")).toContainText("Saved successfully.");
  await ownershipStage.getByRole("button", { name: "Activate Service" }).click();
  await expect(page.getByText("3 of 5 stages ready", { exact: true })).toBeVisible();

  const cadenceStage = page.locator("section").filter({
    has: page.getByRole("heading", { name: "Define delivery cadence" }),
  });
  const anchorOn = runSql(`
    select (pg_catalog.timezone('America/New_York',pg_catalog.statement_timestamp())::date-14)::text;
  `);
  await cadenceStage.locator("summary").filter({ hasText: "New Obligation" }).click();
  await cadenceStage.getByLabel("Stable code").fill(OBLIGATION_CODE);
  await cadenceStage.getByLabel("Title").fill(OBLIGATION_TITLE);
  await cadenceStage.getByLabel("Description (optional)").fill("Fictional guided delivery evidence.");
  await cadenceStage.getByLabel("Schedule").selectOption({ label: "Weekly" });
  await cadenceStage.getByLabel("Anchor business date").fill(anchorOn);
  await cadenceStage.getByRole("button", { name: "Create Draft Obligation" }).click();
  await cadenceStage.getByRole("button", { name: "Activate Obligation" }).click();
  await expect(page.getByText("4 of 5 stages ready", { exact: true })).toBeVisible();

  runSql(`
    set session_replication_role = replica;
    update public.client_service_events as event
    set created_at=(pg_catalog.timezone(
      'America/New_York',pg_catalog.statement_timestamp()
    )::date-10)::timestamp at time zone 'America/New_York'
    from public.client_services as service
    join public.service_definitions as definition
      on definition.id=service.service_definition_id
      and definition.organization_id=service.organization_id
    where event.client_service_id=service.id
      and service.organization_id='${ORGANIZATION_ID}'::uuid
      and definition.code='${SERVICE_CODE}'
      and event.event_type='activated';
    update public.service_obligation_events as event
    set created_at=(pg_catalog.timezone(
      'America/New_York',pg_catalog.statement_timestamp()
    )::date-10)::timestamp at time zone 'America/New_York'
    from public.service_obligations as obligation
    where event.service_obligation_id=obligation.id
      and obligation.organization_id='${ORGANIZATION_ID}'::uuid
      and obligation.code='${OBLIGATION_CODE}'
      and event.event_type='activated';
    set session_replication_role = origin;
  `);

  const workStage = page.locator("section").filter({
    has: page.getByRole("heading", { name: "Surface the first real work" }),
  });
  await workStage.getByRole("button", { name: "Materialize due occurrences" }).click();
  await expect(page.getByText("5 of 5 stages ready", { exact: true })).toBeVisible();
  await expect(workStage.getByText(/materialized open Occurrences? (is|are) tracked/)).toBeVisible();
  await workStage.getByRole("link", { name: "Open Command Center" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);
  await expect(page.getByText(OBLIGATION_TITLE, { exact: false }).first()).toBeVisible();

  await page.goto("/clients");
  await page.getByRole("link", { name: `Open ${CLIENT_NAME}` }).click();
  await expect(page.getByText(CONTACT_NAME, { exact: true })).toBeVisible();
  const locationCard = page.locator("article").filter({ hasText: "41 Guide Street" });
  await expect(locationCard.getByText("Primary Location", { exact: true })).toBeVisible();
  const client360 = page.getByRole("region", { name: "Client 360" });
  await expect(client360.locator("article").filter({ hasText: "Active Services" })
    .getByText("1", { exact: true })).toBeVisible();
  await expect(client360.locator("article").filter({ hasText: "Active Obligations" })
    .getByText("1", { exact: true })).toBeVisible();
  await expect(client360.locator("article").filter({ hasText: "Tracked open Occurrences" })
    .getByText("2", { exact: true })).toBeVisible();

  const visibleText = await page.locator("main").innerText();
  expect(visibleText).not.toMatch(/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/i);
});

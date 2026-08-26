import { spawnSync } from "node:child_process";
import { expect, test, type Page } from "@playwright/test";

const OWNER_EMAIL = process.env.PLAYWRIGHT_LOCAL_OWNER_EMAIL ?? "owner@example.com";
const OWNER_PASSWORD = process.env.PLAYWRIGHT_LOCAL_OWNER_PASSWORD ?? "AtlasDev123!";
const PRIMARY_ORGANIZATION_NAME = process.env.PLAYWRIGHT_LOCAL_OWNER_ORGANIZATION ?? "304 Growth Systems";
const ORGANIZATION_NAME = "Atlas Pilot Readiness Lab";
const ORGANIZATION_ID = "fcb00000-0000-4000-8000-000000000001";
const MEMBERSHIP_ID = "fcc00000-0000-4000-8000-000000000001";
const SERVICE_CODE = "pilot_weekly_care";
const SERVICE_NAME = "Pilot Weekly Care";
const CLIENT_NAME = "Fictional Pilot Client";
const OBLIGATION_CODE = "weekly_pilot_review";
const OBLIGATION_TITLE = "Weekly Pilot Review";
const COMPLETION_SUMMARY = "Completed the fictional pilot review.";
let primaryOrganizationId = "";
let ownerDisplayName = "";

function runSql(sql: string): string {
  const result = spawnSync("docker", [
    "exec", "-i", "supabase_db_atlas-app", "psql", "-U", "postgres",
    "-d", "postgres", "-v", "ON_ERROR_STOP=1", "-Atq",
  ], { input: sql, encoding: "utf8", windowsHide: true });
  if (result.status !== 0) {
    throw new Error(`Pilot readiness browser fixture failed: ${result.stderr || result.stdout}`);
  }
  return result.stdout.trim();
}

function formatDate(value: string): string {
  return new Intl.DateTimeFormat("en-US", {
    year: "numeric",
    month: "short",
    day: "numeric",
    timeZone: "UTC",
  }).format(new Date(`${value}T00:00:00Z`));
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
          raise exception 'PILOT_READINESS_RESIDUE';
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
    throw new Error("Pilot readiness primary Owner fixture is unavailable.");
  }
  cleanupFixture();
  runSql(`
    insert into public.organizations(
      id,name,timezone,timezone_confirmed,status
    ) values(
      '${ORGANIZATION_ID}'::uuid,'${ORGANIZATION_NAME}','UTC',false,'active'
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
  runSql(`
    update public.organization_memberships set role='owner'
    where id='${MEMBERSHIP_ID}'::uuid;
  `);
  cleanupFixture();
});

test("builds an authoritative pilot foundation and completes its first recurrence", async ({ page }) => {
  test.setTimeout(180_000);
  await signIn(page);

  await page.goto("/organizations/select");
  const selector = page.getByLabel("Organization");
  await selector.selectOption({ label: ORGANIZATION_NAME });
  await page.getByRole("button", { name: "Continue" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);
  await expect(page.getByRole("heading", { name: "Build the pilot foundation" })).toBeVisible();
  await expect(page.getByText("0 of 5 configured", { exact: true })).toBeVisible();

  runSql(`update public.organization_memberships set role='finance' where id='${MEMBERSHIP_ID}'::uuid;`);
  await page.reload();
  const coarsePanel = page.getByRole("heading", {
    name: "Workspace setup needs administrator attention",
  }).locator("..");
  await expect(coarsePanel).toBeVisible();
  await expect(coarsePanel.getByText("Create the first Client")).toHaveCount(0);
  await expect(coarsePanel.getByRole("link")).toHaveCount(0);

  runSql(`update public.organization_memberships set role='advertiser' where id='${MEMBERSHIP_ID}'::uuid;`);
  await page.goto("/dashboard");
  await expect(page).toHaveURL(/\/organizations\/select$/);
  await expect(page.getByLabel("Organization")).not.toContainText(ORGANIZATION_NAME);
  runSql(`update public.organization_memberships set role='owner' where id='${MEMBERSHIP_ID}'::uuid;`);
  await page.goto("/dashboard");
  await expect(page).toHaveURL(/\/dashboard$/);

  await page.goto("/organizations/settings#timezone");
  await page.getByLabel("IANA timezone").fill("America/Chicago");
  await page.getByRole("button", { name: "Confirm timezone" }).click();
  await expect(page.getByRole("button", { name: "Timezone saved" })).toBeVisible();
  await page.goto("/dashboard");
  await expect(page.getByText("1 of 5 configured", { exact: true })).toBeVisible();
  await expect(page.getByRole("heading", { name: "No current attention required" })).toHaveCount(0);
  await expect(page.getByText("No service attention items are visible for your role right now.")).toBeVisible();
  await expect(page.getByText("No Task follow-up items are visible for your role right now.")).toBeVisible();

  await page.goto("/services");
  await page.getByText("Add a Service", { exact: true }).click();
  await page.getByLabel("Service name").fill(SERVICE_NAME);
  await page.getByLabel(/^Service key/).fill(SERVICE_CODE);
  await page.getByLabel("Description").fill("Fictional weekly care for controlled pilot validation.");
  await page.getByRole("button", { name: "Create draft Service" }).click();
  await expect(page.getByRole("status")).toContainText("Service saved.");
  await page.getByRole("link", { name: "Draft", exact: true }).click();
  const serviceCard = page.locator("article").filter({ hasText: SERVICE_NAME });
  await serviceCard.getByRole("button", { name: "Activate Service" }).click();
  await expect.poll(() => runSql(`
    select status from public.service_definitions
    where organization_id='${ORGANIZATION_ID}'::uuid and code='${SERVICE_CODE}';
  `)).toBe("active");
  await page.goto("/dashboard");
  await expect(page.getByText("2 of 5 configured", { exact: true })).toBeVisible();

  await page.goto("/clients");
  await page.getByText("New Client", { exact: true }).click();
  await page.getByLabel("Client name").fill(CLIENT_NAME);
  await page.getByLabel("Initial account owner").selectOption({ label: ownerDisplayName });
  await page.getByRole("button", { name: "Create Client" }).click();
  await expect(page.getByRole("heading", { level: 1, name: CLIENT_NAME })).toBeVisible();
  await page.goto("/dashboard");
  await expect(page.getByText("3 of 5 configured", { exact: true })).toBeVisible();

  await page.goto("/clients");
  await page.getByRole("link", { name: `Open ${CLIENT_NAME}` }).click();
  await page.getByText("Add Service", { exact: true }).click();
  await page.getByLabel("Active Service Definition").selectOption({ label: SERVICE_NAME });
  await page.getByRole("button", { name: "Add Draft Service" }).click();
  await page.getByRole("link", { name: `Open ${SERVICE_NAME}` }).click();
  const administration = page.getByRole("heading", { name: "Service administration" }).locator("..");
  await administration.getByLabel("Primary Service owner").selectOption({ label: ownerDisplayName });
  await administration.getByRole("button", { name: "Update Service owner" }).click();
  await expect(administration.getByRole("status")).toContainText("Saved successfully.");
  await administration.getByRole("button", { name: "Activate Service" }).click();
  await expect.poll(() => runSql(`
    select service.status
    from public.client_services as service
    join public.service_definitions as definition
      on definition.id=service.service_definition_id
      and definition.organization_id=service.organization_id
    where service.organization_id='${ORGANIZATION_ID}'::uuid
      and definition.code='${SERVICE_CODE}';
  `)).toBe("active");
  await page.goto("/dashboard");
  await expect(page.getByText("4 of 5 configured", { exact: true })).toBeVisible();

  const anchorOn = runSql(`
    select (pg_catalog.timezone('America/Chicago',pg_catalog.statement_timestamp())::date-14)::text;
  `);
  await page.goto("/clients");
  await page.getByRole("link", { name: `Open ${CLIENT_NAME}` }).click();
  await page.getByRole("link", { name: `Open ${SERVICE_NAME}` }).click();
  await page.getByText("New Obligation", { exact: true }).click();
  await page.getByLabel("Stable code").fill(OBLIGATION_CODE);
  await page.getByLabel("Title").fill(OBLIGATION_TITLE);
  await page.getByLabel("Description (optional)").fill("Fictional recurring pilot evidence.");
  await page.getByLabel("Schedule").selectOption({ label: "Weekly" });
  await page.getByLabel("Anchor business date").fill(anchorOn);
  await page.getByRole("button", { name: "Create Draft Obligation" }).click();
  await page.getByRole("link", { name: `Open ${OBLIGATION_TITLE}` }).click();
  await page.getByRole("button", { name: "Activate Obligation" }).click();
  await expect.poll(() => runSql(`
    select obligation.status from public.service_obligations as obligation
    where obligation.organization_id='${ORGANIZATION_ID}'::uuid
      and obligation.code='${OBLIGATION_CODE}';
  `)).toBe("active");
  runSql(`
    set session_replication_role = replica;
    update public.client_service_events as event
    set created_at=(pg_catalog.timezone(
      'America/Chicago',pg_catalog.statement_timestamp()
    )::date-10)::timestamp at time zone 'America/Chicago'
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
      'America/Chicago',pg_catalog.statement_timestamp()
    )::date-10)::timestamp at time zone 'America/Chicago'
    from public.service_obligations as obligation
    where event.service_obligation_id=obligation.id
      and obligation.organization_id='${ORGANIZATION_ID}'::uuid
      and obligation.code='${OBLIGATION_CODE}'
      and event.event_type='activated';
    set session_replication_role = origin;
  `);

  await page.goto("/dashboard");
  await expect(page.getByRole("heading", { name: "Pilot foundation configured" })).toBeVisible();
  const visibleText = await page.locator("main").innerText();
  expect(visibleText).not.toMatch(/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/i);

  await page.goto("/clients");
  await page.getByRole("link", { name: `Open ${CLIENT_NAME}` }).click();
  await page.getByRole("link", { name: `Open ${SERVICE_NAME}` }).click();
  await page.getByRole("link", { name: `Open ${OBLIGATION_TITLE}` }).click();
  await page.getByRole("button", { name: "Materialize due occurrences" }).click();
  await expect(page.getByRole("status")).toContainText("2 occurrences created.");
  const dates = runSql(`
    select pg_catalog.string_agg(occurrence.scheduled_on::text,'|' order by occurrence.scheduled_on)
    from public.service_obligation_occurrences as occurrence
    join public.service_obligations as obligation
      on obligation.id=occurrence.service_obligation_id
      and obligation.organization_id=occurrence.organization_id
    where obligation.organization_id='${ORGANIZATION_ID}'::uuid
      and obligation.code='${OBLIGATION_CODE}';
  `).split("|");
  expect(dates).toHaveLength(2);
  const overdueRow = page.getByRole("row").filter({ hasText: formatDate(dates[0]) });
  await overdueRow.getByText("Satisfy occurrence", { exact: true }).click();
  await overdueRow.getByLabel("Completion summary").fill(COMPLETION_SUMMARY);
  await overdueRow.getByRole("button", { name: "Confirm satisfied" }).click();
  await expect.poll(() => runSql(`
    select pg_catalog.string_agg(
      occurrence.status,'|' order by occurrence.scheduled_on
    )
    from public.service_obligation_occurrences as occurrence
    join public.service_obligations as obligation
      on obligation.id=occurrence.service_obligation_id
    where obligation.organization_id='${ORGANIZATION_ID}'::uuid
      and obligation.code='${OBLIGATION_CODE}';
  `)).toBe("satisfied|open");
  await expect(page.getByRole("row").filter({ hasText: formatDate(dates[1]) })).toBeVisible();

  await page.goto("/dashboard");
  await expect(page.getByRole("heading", { name: "Pilot foundation configured" })).toBeVisible();
  await expect(page.getByText(OBLIGATION_TITLE, { exact: false }).first()).toBeVisible();
});

import { spawnSync } from "node:child_process";
import { expect, test } from "@playwright/test";

const OWNER_EMAIL = process.env.PLAYWRIGHT_LOCAL_OWNER_EMAIL ?? "owner@example.com";
const OWNER_PASSWORD = process.env.PLAYWRIGHT_LOCAL_OWNER_PASSWORD ?? "AtlasDev123!";
const ORGANIZATION_NAME = process.env.PLAYWRIGHT_LOCAL_OWNER_ORGANIZATION ?? "304 Growth Systems";
const CLIENT_ID = "fc400000-0000-4000-8000-000000000001";
const SERVICE_DEFINITION_ID = "fc500000-0000-4000-8000-000000000001";
const CLIENT_SERVICE_ID = "fc600000-0000-4000-8000-000000000001";
const OBLIGATION_ID = "fc700000-0000-4000-8000-000000000001";
const CLIENT_SERVICE_EVENT_ID = "fcb00000-0000-4000-8000-000000000001";
const OBLIGATION_EVENT_ID = "fcc00000-0000-4000-8000-000000000001";
const CLIENT_NAME = "Service Browser Client";
const SERVICE_NAME = "Website Care";
const OBLIGATION_TITLE = "Weekly Website Care Review";
const COMPLETION_SUMMARY = "Reviewed website health and recorded the delivery outcome.";

function runSql(sql: string): string {
  const result = spawnSync("docker", [
    "exec", "-i", "supabase_db_atlas-app", "psql", "-U", "postgres",
    "-d", "postgres", "-v", "ON_ERROR_STOP=1", "-Atq",
  ], { input: sql, encoding: "utf8", windowsHide: true });
  if (result.status !== 0) {
    throw new Error(`Service browser fixture failed: ${result.stderr || result.stdout}`);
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

const cleanupSql = `
  begin;
  set local session_replication_role = replica;
  delete from public.service_occurrence_operation_results
  where organization_id in (
    select organization_id from public.service_occurrence_operations
    where service_obligation_id='${OBLIGATION_ID}'::uuid
  ) and operation_id in (
    select operation_id from public.service_occurrence_operations
    where service_obligation_id='${OBLIGATION_ID}'::uuid
  );
  delete from public.service_occurrence_resolution_evidence
  where occurrence_id in (
    select id from public.service_obligation_occurrences
    where service_obligation_id='${OBLIGATION_ID}'::uuid
  );
  delete from public.service_occurrence_operations
  where service_obligation_id='${OBLIGATION_ID}'::uuid;
  delete from public.service_obligation_occurrences
  where service_obligation_id='${OBLIGATION_ID}'::uuid;
  delete from public.service_obligation_events
  where service_obligation_id='${OBLIGATION_ID}'::uuid;
  delete from public.service_obligation_operations
  where service_obligation_id='${OBLIGATION_ID}'::uuid;
  delete from public.service_obligations where id='${OBLIGATION_ID}'::uuid;
  delete from public.client_service_events
  where client_service_id='${CLIENT_SERVICE_ID}'::uuid;
  delete from public.client_service_operations
  where client_service_id='${CLIENT_SERVICE_ID}'::uuid;
  delete from public.client_services where id='${CLIENT_SERVICE_ID}'::uuid;
  delete from public.service_definition_events
  where service_definition_id='${SERVICE_DEFINITION_ID}'::uuid;
  delete from public.service_definition_operations
  where service_definition_id='${SERVICE_DEFINITION_ID}'::uuid;
  delete from public.service_definitions where id='${SERVICE_DEFINITION_ID}'::uuid;
  delete from public.clients where id='${CLIENT_ID}'::uuid;
  commit;
`;

test.beforeAll(() => {
  runSql(cleanupSql);
  runSql(`
    do $fixture$
    declare
      v_organization_id uuid;
      v_owner_membership_id uuid;
      v_timezone text;
      v_today date;
    begin
      select organization.id, organization.timezone
      into strict v_organization_id, v_timezone
      from public.organizations as organization
      where organization.name='${ORGANIZATION_NAME}'
        and organization.status='active';
      select membership.id into strict v_owner_membership_id
      from public.organization_memberships as membership
      join auth.users as actor on actor.id=membership.user_id
      where membership.organization_id=v_organization_id
        and actor.email='${OWNER_EMAIL}'
        and membership.role='owner'
        and membership.status='active';
      v_today := pg_catalog.timezone(
        v_timezone, pg_catalog.statement_timestamp()
      )::date;

      insert into public.clients(
        id,organization_id,name,normalized_name,status,
        primary_account_owner_membership_id
      ) values(
        '${CLIENT_ID}'::uuid,v_organization_id,'${CLIENT_NAME}',
        'service browser client','active',v_owner_membership_id
      );
      insert into public.service_definitions(
        id,organization_id,code,name,status
      ) values(
        '${SERVICE_DEFINITION_ID}'::uuid,v_organization_id,
        'service_browser_website_care','${SERVICE_NAME}','active'
      );
      insert into public.client_services(
        id,organization_id,client_id,service_definition_id,status,
        primary_owner_membership_id,started_on
      ) values(
        '${CLIENT_SERVICE_ID}'::uuid,v_organization_id,'${CLIENT_ID}'::uuid,
        '${SERVICE_DEFINITION_ID}'::uuid,'active',v_owner_membership_id,
        v_today-14
      );
      insert into public.service_obligations(
        id,organization_id,client_service_id,code,title,description,status,
        schedule_type,anchor_on
      ) values(
        '${OBLIGATION_ID}'::uuid,v_organization_id,
        '${CLIENT_SERVICE_ID}'::uuid,'weekly_website_review',
        '${OBLIGATION_TITLE}','Review website health and record the outcome.',
        'active','weekly',v_today-14
      );
      insert into public.client_service_events(
        id,organization_id,client_service_id,actor_membership_id,event_type,
        new_values,created_at
      ) values(
        '${CLIENT_SERVICE_EVENT_ID}'::uuid,v_organization_id,
        '${CLIENT_SERVICE_ID}'::uuid,v_owner_membership_id,'activated',
        '{"status":"active"}',
        (v_today-14)::timestamp at time zone v_timezone
      );
      insert into public.service_obligation_events(
        id,organization_id,service_obligation_id,actor_membership_id,
        event_type,new_values,created_at
      ) values(
        '${OBLIGATION_EVENT_ID}'::uuid,v_organization_id,
        '${OBLIGATION_ID}'::uuid,v_owner_membership_id,'activated',
        '{"status":"active"}',
        (v_today-10)::timestamp at time zone v_timezone
      );
    end
    $fixture$;
  `);
});

test.afterAll(() => {
  runSql(cleanupSql);
});

test("completes one recurring service occurrence while preserving the next", async ({ page }) => {
  test.setTimeout(120_000);
  await page.goto("/login");
  await page.getByLabel("Email").fill(OWNER_EMAIL);
  await page.getByLabel("Password").fill(OWNER_PASSWORD);
  await page.getByRole("button", { name: "Sign in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);

  await page.goto(`/clients/${CLIENT_ID}`);
  const client360 = page.getByRole("region", { name: "Client 360" });
  await expect(client360.getByText("Primary contact and location needed", { exact: true }))
    .toBeVisible();
  await expect(client360.locator("article").filter({ hasText: "Current Services" }))
    .toContainText("1");
  await expect(client360.locator("article").filter({ hasText: "Active Services" }))
    .toContainText("1");
  await expect(client360.locator("article").filter({ hasText: "Active Obligations" }))
    .toContainText("1");
  await expect(client360.locator("article").filter({ hasText: "Tracked open Occurrences" }))
    .toContainText("0");
  await expect(client360).toContainText("A zero is not a complete-health claim.");

  await page.goto(
    `/clients/${CLIENT_ID}/services/${CLIENT_SERVICE_ID}/obligations/${OBLIGATION_ID}`,
  );
  await expect(page.getByRole("heading", {
    level: 1,
    name: OBLIGATION_TITLE,
  })).toBeVisible();
  await expect(page.locator("dl").getByText("Weekly", { exact: true })).toBeVisible();
  await page.getByRole("button", { name: "Materialize due occurrences" }).click();
  await expect(page.getByRole("status")).toContainText("2 occurrences created.");
  await expect(page.getByRole("row")).toHaveCount(3);

  const occurrenceDates = runSql(`
    select pg_catalog.string_agg(scheduled_on::text, '|' order by scheduled_on)
    from public.service_obligation_occurrences
    where service_obligation_id='${OBLIGATION_ID}'::uuid;
  `).split("|");
  if (occurrenceDates.length !== 2) {
    throw new Error("Expected exactly two materialized service occurrences.");
  }

  await page.goto(`/clients/${CLIENT_ID}`);
  await expect(page.getByRole("region", { name: "Client 360" })
    .locator("article").filter({ hasText: "Tracked open Occurrences" }))
    .toContainText("2");
  const overdueOn = occurrenceDates[0];
  const currentOn = occurrenceDates[1];
  const overdueLabel = formatDate(overdueOn);
  const currentLabel = formatDate(currentOn);
  const overdueDays = Number(runSql(`
    select pg_catalog.timezone(
      organization.timezone, pg_catalog.statement_timestamp()
    )::date - '${overdueOn}'::date
    from public.organizations as organization
    where organization.name='${ORGANIZATION_NAME}'
      and organization.status='active';
  `));
  expect(overdueDays).toBeGreaterThan(0);

  await page.goto("/dashboard");
  const overdueAttention = page.locator("li")
    .filter({ hasText: overdueOn })
    .filter({
      has: page.getByText(`${OBLIGATION_TITLE} is overdue`, { exact: true }),
    });
  await expect(overdueAttention.getByText(`Client: ${CLIENT_NAME}`)).toBeVisible();
  await expect(overdueAttention.getByText(`${overdueDays} days overdue`)).toBeVisible();
  await overdueAttention.getByRole("link", { name: /^Review Obligation:/ }).click();

  const overdueRow = page.getByRole("row").filter({ hasText: overdueLabel });
  await overdueRow.getByText("Satisfy occurrence", { exact: true }).click();
  await overdueRow.getByLabel("Completion summary").fill(COMPLETION_SUMMARY);
  await overdueRow.getByRole("button", { name: "Confirm satisfied" }).click();
  await expect.poll(() => runSql(`
    select status from public.service_obligation_occurrences
    where service_obligation_id='${OBLIGATION_ID}'::uuid
      and scheduled_on='${overdueOn}'::date;
  `)).toBe("satisfied");

  await page.goto(`/clients/${CLIENT_ID}`);
  await expect(page.getByRole("region", { name: "Client 360" })
    .locator("article").filter({ hasText: "Tracked open Occurrences" }))
    .toContainText("1");

  await page.goto(
    `/clients/${CLIENT_ID}/services/${CLIENT_SERVICE_ID}/obligations/${OBLIGATION_ID}?occurrences=satisfied`,
  );

  const satisfiedRow = page.getByRole("row").filter({ hasText: overdueLabel });
  await expect(satisfiedRow.getByText("satisfied", { exact: true })).toBeVisible();
  await expect(satisfiedRow.getByText(COMPLETION_SUMMARY, { exact: true })).toBeVisible();

  await page.goto("/dashboard");
  await expect(page.locator("li").filter({ hasText: overdueOn })).toHaveCount(0);
  const currentDaysRelative = Number(runSql(`
    select '${currentOn}'::date - pg_catalog.timezone(
      organization.timezone, pg_catalog.statement_timestamp()
    )::date
    from public.organizations as organization
    where organization.name='${ORGANIZATION_NAME}'
      and organization.status='active';
  `));
  expect(currentDaysRelative).toBeLessThanOrEqual(0);
  const currentTitle = currentDaysRelative === 0
    ? `${OBLIGATION_TITLE} is due today`
    : `${OBLIGATION_TITLE} is overdue`;
  const currentAttention = page.locator("li")
    .filter({ hasText: currentOn })
    .filter({ has: page.getByText(currentTitle, { exact: true }) });
  await expect(currentAttention).toBeVisible();
  await currentAttention.getByRole("link", { name: /^Review Obligation:/ }).click();
  await expect(page.getByRole("row").filter({ hasText: currentLabel })).toBeVisible();

  expect(runSql(`
    select pg_catalog.concat_ws('|',
      count(*)::text,
      pg_catalog.count(*) filter (where status='satisfied')::text,
      pg_catalog.count(*) filter (where status='open')::text,
      (select count(*) from public.service_occurrence_resolution_evidence
        where occurrence_id in (select id
          from public.service_obligation_occurrences
          where service_obligation_id='${OBLIGATION_ID}'::uuid))::text,
      (select count(*) from public.service_occurrence_operations
        where service_obligation_id='${OBLIGATION_ID}'::uuid)::text,
      (select count(*) from public.service_occurrence_operation_results
        where occurrence_id in (select id
          from public.service_obligation_occurrences
          where service_obligation_id='${OBLIGATION_ID}'::uuid))::text,
      (select status from public.client_services
        where id='${CLIENT_SERVICE_ID}'::uuid),
      (select status from public.service_obligations
        where id='${OBLIGATION_ID}'::uuid)
    )
    from public.service_obligation_occurrences
    where service_obligation_id='${OBLIGATION_ID}'::uuid;
  `)).toBe("2|1|1|1|2|2|active|active");
});

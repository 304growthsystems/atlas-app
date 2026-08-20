import { spawnSync } from "node:child_process";
import { expect, test } from "@playwright/test";

const OWNER_EMAIL = "owner@example.com";
const OWNER_PASSWORD = "AtlasDev123!";
const ORGANIZATION_NAME = "304 Growth Systems";
const ADVERTISER_ID = "fb400000-0000-4000-8000-000000000001";
const CAMPAIGN_ID = "fb500000-0000-4000-8000-000000000001";
const SLOT_ID = "fb600000-0000-4000-8000-000000000001";
const SOURCE_OPPORTUNITY_ID = "fb700000-0000-4000-8000-000000000001";
const PLACEMENT_ID = "fb800000-0000-4000-8000-000000000001";
const ADVERTISER_NAME = "Renewal Browser Advertiser";
const CAMPAIGN_NAME = "Renewal Browser Campaign";

function runSql(sql: string): string {
  const result = spawnSync("docker", [
    "exec", "-i", "supabase_db_atlas-app", "psql", "-U", "postgres",
    "-d", "postgres", "-v", "ON_ERROR_STOP=1", "-Atq",
  ], { input: sql, encoding: "utf8", windowsHide: true });
  if (result.status !== 0) {
    throw new Error(`Renewal browser fixture failed: ${result.stderr || result.stdout}`);
  }
  return result.stdout.trim();
}

const cleanupSql = `
  begin;
  set local session_replication_role = replica;
  delete from public.audit_events
  where entity_id in (
    select id from public.opportunities
    where renewal_source_campaign_id='${CAMPAIGN_ID}'::uuid
  ) or details->>'source_campaign_id'='${CAMPAIGN_ID}';
  delete from public.renewal_opportunity_operations
  where opportunity_id in (
    select id from public.opportunities
    where renewal_source_campaign_id='${CAMPAIGN_ID}'::uuid
  );
  delete from public.opportunities
  where renewal_source_campaign_id='${CAMPAIGN_ID}'::uuid
    or id='${SOURCE_OPPORTUNITY_ID}'::uuid;
  delete from public.placements where id='${PLACEMENT_ID}'::uuid;
  delete from public.campaign_slots where id='${SLOT_ID}'::uuid;
  delete from public.campaigns where id='${CAMPAIGN_ID}'::uuid;
  delete from public.advertisers where id='${ADVERTISER_ID}'::uuid;
  delete from public.clients where id='${ADVERTISER_ID}'::uuid;
  commit;
`;

test.beforeAll(() => {
  runSql(cleanupSql);
  runSql(`
    do $fixture$
    declare
      v_organization_id uuid;
      v_membership_id uuid;
    begin
      select organization.id into strict v_organization_id
      from public.organizations as organization
      where organization.name='${ORGANIZATION_NAME}' and organization.status='active';
      select membership.id into strict v_membership_id
      from public.organization_memberships as membership
      join auth.users as actor on actor.id=membership.user_id
      where membership.organization_id=v_organization_id
        and actor.email='${OWNER_EMAIL}'
        and membership.role='owner'
        and membership.status='active';

      insert into public.advertisers(id,organization_id,name,normalized_name,category)
      values('${ADVERTISER_ID}'::uuid,v_organization_id,'${ADVERTISER_NAME}',
        'renewal browser advertiser','Test');
      insert into public.campaigns(
        id,organization_id,name,territory,product_type,currency,
        publication_date,sales_deadline,artwork_deadline,proof_deadline,
        print_deadline,mailing_quantity,estimated_printing_cost_cents,
        estimated_postage_cost_cents,configured_slot_count,
        standard_slot_price_cents,status
      ) values(
        '${CAMPAIGN_ID}'::uuid,v_organization_id,'${CAMPAIGN_NAME}',
        'Browser Territory','Postcard','USD','2026-08-10','2026-08-01',
        '2026-08-02','2026-08-03','2026-08-04',1000,0,0,1,10000,'completed'
      );
      insert into public.campaign_slots(
        id,organization_id,campaign_id,identifier,side_or_section,status,
        standard_price_cents,currency
      ) values(
        '${SLOT_ID}'::uuid,v_organization_id,'${CAMPAIGN_ID}'::uuid,
        'Slot 1','Front','sold',10000,'USD'
      );
      insert into public.opportunities(
        id,organization_id,advertiser_id,campaign_id,assigned_membership_id,
        stage,estimated_value_cents
      ) values(
        '${SOURCE_OPPORTUNITY_ID}'::uuid,v_organization_id,'${ADVERTISER_ID}'::uuid,
        '${CAMPAIGN_ID}'::uuid,v_membership_id,'won',10000
      );
      insert into public.placements(
        id,organization_id,campaign_id,campaign_slot_id,advertiser_id,
        opportunity_id,assigned_membership_id,status,sale_price_cents,currency,category
      ) values(
        '${PLACEMENT_ID}'::uuid,v_organization_id,'${CAMPAIGN_ID}'::uuid,
        '${SLOT_ID}'::uuid,'${ADVERTISER_ID}'::uuid,'${SOURCE_OPPORTUNITY_ID}'::uuid,
        v_membership_id,'completed',10000,'USD','Test'
      );
    end
    $fixture$;
  `);
});

test.afterAll(() => {
  runSql(cleanupSql);
});

test("creates one isolated renewal Opportunity from completed history", async ({ page }) => {
  test.setTimeout(120_000);
  await page.goto("/login");
  await page.getByLabel("Email").fill(OWNER_EMAIL);
  await page.getByLabel("Password").fill(OWNER_PASSWORD);
  await page.getByRole("button", { name: "Sign in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);

  const attention = page
    .getByText("Renewal follow-up available", { exact: true })
    .locator("xpath=ancestor::li[1]")
    .filter({ hasText: ADVERTISER_NAME });
  await expect(attention.getByText(`Context: ${ADVERTISER_NAME}`)).toBeVisible();
  await expect(attention.getByText("Next action: Start renewal follow-up")).toBeVisible();
  const pipelineLink = attention.getByRole("link", { name: "Open Pipeline" });
  await expect(pipelineLink).toHaveAttribute("href", /^\/pipeline\?focus=ccn1_[0-9a-f]{64}$/);
  await expect(pipelineLink).not.toHaveAttribute("href", /fb[4-8]00000/i);
  await pipelineLink.click();

  await expect(page).toHaveURL(/\/pipeline\?focus=ccn1_[0-9a-f]{64}$/);
  const candidate = page
    .getByRole("heading", { level: 3, name: ADVERTISER_NAME, exact: true })
    .locator("xpath=ancestor::li[1]");
  await expect(candidate.getByText("Opened from Command Center", { exact: true })).toBeVisible();
  await expect(candidate.getByText(`Prior Campaign: ${CAMPAIGN_NAME}`, { exact: true })).toBeVisible();
  const followUpOn = await page.evaluate(() => {
    const date = new Date();
    date.setDate(date.getDate() + 7);
    const pad = (value: number) => String(value).padStart(2, "0");
    return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
  });
  const form = candidate.getByRole("button", { name: "Start renewal follow-up" })
    .locator("xpath=ancestor::form[1]");
  await form.getByLabel("Next follow-up date").fill(followUpOn);
  await form.getByRole("button", { name: "Start renewal follow-up" }).click();
  await expect(form.getByRole("status")).toHaveText("Renewal follow-up started.");
  await page.reload();

  const active = page.getByText(ADVERTISER_NAME, { exact: true })
    .locator("xpath=ancestor::li[1]");
  await expect(active.getByText("Renewal Due", { exact: true })).toBeVisible();
  await expect(active.getByText(CAMPAIGN_NAME, { exact: true })).toBeVisible();
  await expect(page.getByRole("heading", { level: 3, name: ADVERTISER_NAME })).toHaveCount(0);
  const html = await page.content();
  for (const identifier of [ADVERTISER_ID, CAMPAIGN_ID, SLOT_ID, SOURCE_OPPORTUNITY_ID, PLACEMENT_ID]) {
    expect(html).not.toContain(identifier);
  }

  expect(runSql(`
    select pg_catalog.concat_ws('|',
      count(*)::text,
      pg_catalog.bool_and(campaign_id is null)::text,
      pg_catalog.bool_and(estimated_value_cents is null)::text,
      pg_catalog.bool_and(stage='renewal_due')::text,
      (select count(*) from public.renewal_opportunity_operations
        where opportunity_id in (select id from public.opportunities
          where renewal_source_campaign_id='${CAMPAIGN_ID}'::uuid))::text,
      (select count(*) from public.audit_events where event_type='opportunity.renewal_created'
        and entity_id in (select id from public.opportunities
          where renewal_source_campaign_id='${CAMPAIGN_ID}'::uuid))::text,
      (select status::text from public.campaigns where id='${CAMPAIGN_ID}'::uuid),
      (select status::text from public.placements where id='${PLACEMENT_ID}'::uuid)
    )
    from public.opportunities
    where renewal_source_campaign_id='${CAMPAIGN_ID}'::uuid
      and renewal_source_placement_id='${PLACEMENT_ID}'::uuid;
  `)).toBe("1|true|true|true|1|1|completed|completed");

  await page.goto("/dashboard");
  await expect(
    page.getByText("Renewal follow-up available", { exact: true })
      .locator("xpath=ancestor::li[1]")
      .filter({ hasText: ADVERTISER_NAME }),
  ).toHaveCount(0);
});

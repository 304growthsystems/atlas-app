import { spawnSync } from "node:child_process";
import { expect, test } from "@playwright/test";

const OWNER_EMAIL = process.env.PLAYWRIGHT_LOCAL_OWNER_EMAIL ?? "owner@example.com";
const OWNER_PASSWORD = process.env.PLAYWRIGHT_LOCAL_OWNER_PASSWORD ?? "AtlasDev123!";
const ORGANIZATION_NAME = process.env.PLAYWRIGHT_LOCAL_OWNER_ORGANIZATION ?? "304 Growth Systems";
const ADVERTISER_ID = "fb400000-0000-4000-8000-000000000001";
const CAMPAIGN_ID = "fb500000-0000-4000-8000-000000000001";
const SLOT_ID = "fb600000-0000-4000-8000-000000000001";
const SOURCE_OPPORTUNITY_ID = "fb700000-0000-4000-8000-000000000001";
const PLACEMENT_ID = "fb800000-0000-4000-8000-000000000001";
const TARGET_CAMPAIGN_ID = "fb500000-0000-4000-8000-000000000002";
const TARGET_SLOT_ID = "fb600000-0000-4000-8000-000000000002";
const ADVERTISER_NAME = "Renewal Browser Advertiser";
const CAMPAIGN_NAME = "Renewal Browser Campaign";
const TARGET_CAMPAIGN_NAME = "Renewal Browser Target";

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
  delete from public.placement_payment_requirements
  where placement_id in (
    select placement.id from public.placements as placement
    join public.opportunities as opportunity
      on opportunity.organization_id=placement.organization_id
      and opportunity.id=placement.opportunity_id
    where opportunity.renewal_source_campaign_id='${CAMPAIGN_ID}'::uuid
  );
  delete from public.reservation_opportunity_operations
  where opportunity_id in (
    select id from public.opportunities
    where renewal_source_campaign_id='${CAMPAIGN_ID}'::uuid
  );
  delete from public.audit_events
  where entity_id in (
    select id from public.opportunities
    where renewal_source_campaign_id='${CAMPAIGN_ID}'::uuid
  ) or entity_id in (
    select placement.id from public.placements as placement
    join public.opportunities as opportunity
      on opportunity.organization_id=placement.organization_id
      and opportunity.id=placement.opportunity_id
    where opportunity.renewal_source_campaign_id='${CAMPAIGN_ID}'::uuid
  ) or entity_id in ('${TARGET_CAMPAIGN_ID}'::uuid,'${TARGET_SLOT_ID}'::uuid)
    or details->>'source_campaign_id'='${CAMPAIGN_ID}'
    or details->>'campaign_id'='${TARGET_CAMPAIGN_ID}'
    or details->>'slot_id'='${TARGET_SLOT_ID}';
  delete from public.renewal_opportunity_operations
  where opportunity_id in (
    select id from public.opportunities
    where renewal_source_campaign_id='${CAMPAIGN_ID}'::uuid
  );
  delete from public.placements
  where opportunity_id in (
    select id from public.opportunities
    where renewal_source_campaign_id='${CAMPAIGN_ID}'::uuid
  );
  delete from public.opportunities
  where renewal_source_campaign_id='${CAMPAIGN_ID}'::uuid
    or id='${SOURCE_OPPORTUNITY_ID}'::uuid;
  delete from public.placements where id='${PLACEMENT_ID}'::uuid;
  delete from public.campaign_slots where id='${SLOT_ID}'::uuid;
  delete from public.campaign_slots where id='${TARGET_SLOT_ID}'::uuid;
  delete from public.campaigns where id in ('${CAMPAIGN_ID}'::uuid,'${TARGET_CAMPAIGN_ID}'::uuid);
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
      ),(
        '${TARGET_CAMPAIGN_ID}'::uuid,v_organization_id,'${TARGET_CAMPAIGN_NAME}',
        'Browser Territory','Postcard','USD','2027-08-10','2027-08-01',
        '2027-08-02','2027-08-03','2027-08-04',1000,0,0,1,12500,'selling'
      );
      insert into public.campaign_slots(
        id,organization_id,campaign_id,identifier,side_or_section,status,
        standard_price_cents,currency
      ) values(
        '${SLOT_ID}'::uuid,v_organization_id,'${CAMPAIGN_ID}'::uuid,
        'Slot 1','Front','sold',10000,'USD'
      ),(
        '${TARGET_SLOT_ID}'::uuid,v_organization_id,'${TARGET_CAMPAIGN_ID}'::uuid,
        'Renewal Slot 1','Front','available',12500,'USD'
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

test("links completed Campaign renewal history into the existing sale workflow", async ({ page }) => {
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
  await expect.poll(() => runSql(`
    select count(*) from public.opportunities
    where renewal_source_campaign_id='${CAMPAIGN_ID}'::uuid
      and renewal_source_placement_id='${PLACEMENT_ID}'::uuid;
  `), { timeout: 15_000 }).toBe("1");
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

  const reserveLink = active.getByRole("link", { name: "Choose Campaign and reserve" });
  await expect(reserveLink).toHaveAttribute("href", /^\/campaigns\?renewal=cc1_[0-9a-f]{64}$/);
  await reserveLink.click();
  await expect(page).toHaveURL(/\/campaigns\?renewal=cc1_[0-9a-f]{64}$/);
  await expect(page.getByText("Choose a selling Campaign", { exact: true })).toBeVisible();
  const targetCampaignLink = page.getByRole("link", {
    name: new RegExp(TARGET_CAMPAIGN_NAME),
  });
  await expect(targetCampaignLink).toHaveAttribute(
    "href",
    new RegExp(`^/campaigns/${TARGET_CAMPAIGN_ID}\\?renewal=cc1_[0-9a-f]{64}$`),
  );
  await targetCampaignLink.click();
  await expect(page).toHaveURL(
    new RegExp(`/campaigns/${TARGET_CAMPAIGN_ID}\\?renewal=cc1_[0-9a-f]{64}$`),
  );

  const slotCard = page.getByRole("heading", { name: "Renewal Slot 1" })
    .locator("xpath=ancestor::article[1]");
  await expect(slotCard.getByLabel("Advertiser")).toHaveValue(/^cc1_[0-9a-f]{64}$/);
  await expect(slotCard.getByLabel("Advertiser")).not.toHaveValue(ADVERTISER_ID);
  await expect(slotCard.getByText(/Using the active renewal after Renewal Browser Campaign/))
    .toBeVisible();
  await slotCard.getByRole("button", { name: "Confirm reservation" }).click();
  await expect(slotCard.getByText("Placement:").locator("strong"))
    .toHaveText("reserved", { ignoreCase: true });
  await expect(slotCard.getByText("Opportunity:").locator("strong"))
    .toHaveText("reserved", { ignoreCase: true });

  await page.goto("/pipeline");
  const reservedWork = page.getByText(ADVERTISER_NAME, { exact: true })
    .locator("xpath=ancestor::li[1]");
  await expect(reservedWork.getByText("Reserved", { exact: true })).toBeVisible();
  const continuation = reservedWork.getByRole("link", {
    name: /Reservation started\. Continue the existing sale workflow/,
  });
  await expect(continuation).toHaveAttribute(
    "href",
    /^\/campaigns\?destination=ccn1_[0-9a-f]{64}$/,
  );
  await expect(continuation).not.toHaveAttribute("href", new RegExp(TARGET_CAMPAIGN_ID, "i"));
  await continuation.click();
  await expect(page).toHaveURL(new RegExp(`/campaigns/${TARGET_CAMPAIGN_ID}$`));
  await expect(page.getByRole("heading", { level: 1, name: TARGET_CAMPAIGN_NAME }))
    .toBeVisible();

  await page.goto("/payments");
  const paymentRecord = page.getByRole("heading", {
    name: new RegExp(`${ADVERTISER_NAME}.*${TARGET_CAMPAIGN_NAME}.*Renewal Slot 1`),
  }).locator("../..");
  await paymentRecord.getByRole("button", { name: "Create payment requirement" }).click();
  await expect(paymentRecord.getByRole("status"))
    .toContainText("Payment requirement established");

  expect(runSql(`
    select pg_catalog.concat_ws('|',
      count(*)::text,
      pg_catalog.bool_and(opportunity.stage='reserved')::text,
      pg_catalog.bool_and(opportunity.campaign_id='${TARGET_CAMPAIGN_ID}'::uuid)::text,
      pg_catalog.bool_and(opportunity.renewal_source_campaign_id='${CAMPAIGN_ID}'::uuid)::text,
      pg_catalog.bool_and(opportunity.renewal_source_placement_id='${PLACEMENT_ID}'::uuid)::text,
      pg_catalog.bool_and(placement.campaign_slot_id='${TARGET_SLOT_ID}'::uuid)::text,
      pg_catalog.bool_and(placement.status='reserved')::text,
      (select count(*) from public.reservation_opportunity_operations as operation
        join public.opportunities as reserved_opportunity
          on reserved_opportunity.organization_id=operation.organization_id
          and reserved_opportunity.id=operation.opportunity_id
        where reserved_opportunity.renewal_source_campaign_id='${CAMPAIGN_ID}'::uuid)::text,
      (select count(*) from public.placement_payment_requirements as requirement
        join public.placements as reserved_placement
          on reserved_placement.organization_id=requirement.organization_id
          and reserved_placement.id=requirement.placement_id
        join public.opportunities as reserved_opportunity
          on reserved_opportunity.organization_id=reserved_placement.organization_id
          and reserved_opportunity.id=reserved_placement.opportunity_id
        where reserved_opportunity.renewal_source_campaign_id='${CAMPAIGN_ID}'::uuid)::text,
      (select count(*) from public.artwork_packages as package
        join public.placements as reserved_placement
          on reserved_placement.organization_id=package.organization_id
          and reserved_placement.id=package.placement_id
        join public.opportunities as reserved_opportunity
          on reserved_opportunity.organization_id=reserved_placement.organization_id
          and reserved_opportunity.id=reserved_placement.opportunity_id
        where reserved_opportunity.renewal_source_campaign_id='${CAMPAIGN_ID}'::uuid)::text,
      (select status::text from public.campaigns where id='${CAMPAIGN_ID}'::uuid),
      (select status::text from public.placements where id='${PLACEMENT_ID}'::uuid)
    )
    from public.opportunities as opportunity
    join public.placements as placement
      on placement.organization_id=opportunity.organization_id
      and placement.opportunity_id=opportunity.id
    where opportunity.renewal_source_campaign_id='${CAMPAIGN_ID}'::uuid;
  `)).toBe("1|true|true|true|true|true|true|1|1|0|completed|completed");

  await page.goto("/dashboard");
  await expect(
    page.getByText("Renewal follow-up available", { exact: true })
      .locator("xpath=ancestor::li[1]")
      .filter({ hasText: ADVERTISER_NAME }),
  ).toHaveCount(0);
});

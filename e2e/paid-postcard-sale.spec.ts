import { expect, test, type Page } from "@playwright/test";

const OWNER_EMAIL = process.env.PLAYWRIGHT_LOCAL_OWNER_EMAIL ?? "owner@example.com";
const OWNER_PASSWORD = process.env.PLAYWRIGHT_LOCAL_OWNER_PASSWORD ?? "AtlasDev123!";

async function signIn(page: Page) {
  await page.goto("/login");
  await page.getByLabel("Email").fill(OWNER_EMAIL);
  await page.getByLabel("Password").fill(OWNER_PASSWORD);
  await page.getByRole("button", { name: "Sign in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);
}

test("owner completes a paid postcard sale through the real UI", async ({ page }) => {
  const suffix = String(Date.now());
  const advertiserName = `A1 Dental ${suffix}`;
  const campaignName = `A1 Paid Postcard ${suffix}`;

  await signIn(page);

  await page.goto("/advertisers/new");
  await page.getByLabel("Business name").fill(advertiserName);
  await page.getByLabel("Category").fill(`Dental ${suffix}`);
  await page.getByLabel("Primary contact name").fill("Alex Morgan");
  await page.getByLabel("Email").fill(`billing-${suffix}@example.com`);
  await page.getByLabel("Phone").fill("555-0100");
  await page.getByLabel("Address line 1").fill("1 Main Street");
  await page.getByLabel("City").fill("Wheeling");
  await page.getByLabel("State").fill("WV");
  await page.getByLabel("Postal code").fill("26003");
  await page.getByRole("button", { name: "Create advertiser" }).click();
  await expect(page).toHaveURL(/\/advertisers\?created=1$/);
  await expect(page.getByText(advertiserName)).toBeVisible();

  await page.goto("/campaigns/new");
  await page.getByLabel("Campaign name").fill(campaignName);
  await page.getByLabel("Territory").fill("Ohio Valley");
  await page.getByLabel("Product type").fill("Postcard");
  await page.getByLabel("Mail or publication date").fill("2028-03-05");
  await page.getByLabel("Sales deadline").fill("2028-03-01");
  await page.getByLabel("Artwork deadline").fill("2028-03-02");
  await page.getByLabel("Proof deadline").fill("2028-03-03");
  await page.getByLabel("Print deadline").fill("2028-03-04");
  await page.getByLabel("Mailing quantity").fill("1000");
  await page.getByLabel("Estimated printing cost ($)").fill("20.00");
  await page.getByLabel("Estimated postage cost ($)").fill("30.00");
  await page.getByLabel("Number of campaign slots").fill("1");
  await page.getByLabel("Standard slot price ($)").fill("100.00");
  await page.getByRole("button", { name: "Create campaign and slots" }).click();
  await expect(page).toHaveURL(/\/campaigns\/[0-9a-f-]{36}$/i);
  const campaignUrl = page.url();
  await expect(page.getByRole("heading", { level: 1, name: campaignName })).toBeVisible();

  const slotCard = page.getByRole("heading", { name: "Slot 1" }).locator("xpath=ancestor::article[1]");
  await slotCard.getByLabel("Advertiser").selectOption({ label: advertiserName });
  await slotCard.getByRole("button", { name: "Confirm reservation" }).click();
  await expect(slotCard.getByText("Placement:").locator("strong")).toHaveText("reserved", { ignoreCase: true });
  await expect(slotCard.getByText("Opportunity:").locator("strong")).toHaveText("reserved", { ignoreCase: true });

  await page.goto("/payments");
  const placementRecord = page.getByRole("heading", {
    name: new RegExp(`${advertiserName}.*${campaignName}.*Slot 1`),
  }).locator("../..");
  await placementRecord.getByRole("button", { name: "Create payment requirement" }).click();
  await expect(placementRecord.getByRole("status")).toContainText("Payment requirement established");

  await page.reload();
  const receiptForm = page.getByRole("heading", { name: "Record payment receipt" }).locator("..");
  await receiptForm.getByLabel("Advertiser").selectOption({ label: advertiserName });
  await receiptForm.getByLabel("Gross amount").fill("100.00");
  await receiptForm.getByLabel("Currency").fill("USD");
  await receiptForm.getByLabel("Received date and time").fill("2026-08-16T12:00");
  await receiptForm.getByLabel("Payment method").selectOption("ach");
  await receiptForm.getByRole("button", { name: "Record payment receipt" }).click();
  await expect(receiptForm.getByRole("status")).toContainText("Payment receipt recorded");

  await page.goto("/dashboard");
  const clearanceAttention = page.getByText("Receipt clearance required", { exact: true })
    .locator("xpath=ancestor::li[1]")
    .filter({ hasText: campaignName });
  const clearanceLink = clearanceAttention.getByRole("link", { name: /Open Payments/ });
  await expect(clearanceLink).toHaveAttribute("href", /^\/payments\?focus=ccn1_[0-9a-f]{64}$/);
  await clearanceLink.click();
  await expect(page).toHaveURL(/\/payments\?focus=ccn1_[0-9a-f]{64}$/);
  await expect(page.getByText("Resolution candidate from Command Center", { exact: true })).toBeVisible();
  await expect(page.getByText("Opened from Command Center", { exact: true })).toBeVisible();

  const unclearedReceipt = page.getByRole("heading", {
    level: 3,
    name: advertiserName,
    exact: true,
  }).locator("xpath=ancestor::article[1]");
  const clearanceForm = unclearedReceipt.getByRole("heading", { name: "Clear payment receipt" }).locator("..");
  await clearanceForm.getByLabel("Cleared date and time").fill("2026-08-16T12:30");
  await clearanceForm.getByRole("button", { name: "Record receipt clearance" }).click();
  await expect(clearanceForm.getByRole("status")).toContainText("Payment receipt cleared");

  await page.goto("/dashboard");
  const allocationAttention = page.getByText("Receipt allocation required", { exact: true })
    .locator("xpath=ancestor::li[1]")
    .filter({ hasText: campaignName });
  const allocationLink = allocationAttention.getByRole("link", { name: /Open Payments/ });
  await expect(allocationLink).toHaveAttribute("href", /^\/payments\?focus=ccn1_[0-9a-f]{64}$/);
  await allocationLink.click();
  await expect(page).toHaveURL(/\/payments\?focus=ccn1_[0-9a-f]{64}$/);

  const clearedReceipt = page.getByRole("heading", {
    level: 3,
    name: advertiserName,
    exact: true,
  }).locator("xpath=ancestor::article[1]");
  const allocationForm = clearedReceipt.getByRole("heading", { name: "Allocate receipt to placement requirement" }).locator("..");
  await expect(allocationForm.getByLabel("Placement requirement")).not.toHaveValue("");
  await allocationForm.getByLabel("Allocation amount").fill("100.00");
  await allocationForm.getByRole("button", { name: "Allocate payment" }).click();
  await expect(allocationForm.getByRole("status")).toContainText("Payment allocated to the placement");

  await page.reload();
  const satisfiedPlacement = page.getByRole("heading", {
    name: new RegExp(`${advertiserName}.*${campaignName}.*Slot 1`),
  }).locator("../..");
  await expect(satisfiedPlacement.getByText("Satisfied", { exact: true })).toBeVisible();
  await satisfiedPlacement.getByRole("button", { name: "Confirm Sale" }).click();
  await expect(page.getByText("Sale confirmed.", { exact: true })).toBeVisible();

  await page.goto(campaignUrl);
  const soldSlot = page.getByRole("heading", { name: "Slot 1" }).locator("xpath=ancestor::article[1]");
  await expect(soldSlot.getByText("sold", { exact: true })).toBeVisible();
  await expect(soldSlot.getByText("Placement:").locator("strong")).toHaveText("confirmed", { ignoreCase: true });
  await expect(soldSlot.getByText("Opportunity:").locator("strong")).toHaveText("won", { ignoreCase: true });
  await expect(soldSlot.getByText("Sale confirmed.", { exact: true })).toBeVisible();
  await expect(soldSlot.getByText(`${advertiserName} owns Slot 1.`)).toBeVisible();
  await expect(soldSlot.getByText("Placement Confirmed · Slot Sold · Opportunity Won")).toBeVisible();
  await expect(soldSlot.getByRole("link", { name: "obtain or complete artwork" })).toHaveAttribute("href", "/artwork");
});

test("owner can reach the selected Organization timezone correction screen", async ({ page }) => {
  await signIn(page);
  await page.goto("/organizations/settings#timezone");

  await expect(page.getByRole("heading", { level: 1, name: "Organization Settings" })).toBeVisible();
  await expect(page.getByRole("heading", { level: 2, name: "Timezone" })).toBeVisible();
  const timezone = page.getByLabel("IANA timezone");
  await expect(timezone).toHaveValue("America/New_York");
  await page.getByRole("button", { name: "Save timezone" }).click();
  await expect(page.getByRole("status")).toContainText("Timezone already confirmed");
  await expect(page.getByRole("button", { name: "Timezone saved" })).toBeDisabled();
});

import { expect, test } from "@playwright/test";

function requireFixture(name: string): string {
  const value = process.env[name]?.trim();
  if (!value) {
    throw new Error(
      `Missing ${name}. Run this journey through npm run test:acceptance.`,
    );
  }
  return value;
}

const email = requireFixture("PLAYWRIGHT_ONBOARDING_EMAIL");
const password = requireFixture("PLAYWRIGHT_ONBOARDING_PASSWORD");
const organizationName = requireFixture("PLAYWRIGHT_ONBOARDING_ORGANIZATION");
const timezone = requireFixture("PLAYWRIGHT_ONBOARDING_TIMEZONE");

test("an Auth-only user explicitly configures the first Organization timezone", async ({ page }) => {
  await page.goto("/login");
  await page.getByLabel("Email").fill(email);
  await page.getByLabel("Password").fill(password);
  await page.getByRole("button", { name: "Sign in" }).click();

  await expect(page).toHaveURL(/\/onboarding$/);
  await expect(page.getByRole("heading", { name: "Create your organization" })).toBeVisible();
  await page.getByLabel("Organization name").fill(organizationName);
  await page.getByLabel("IANA timezone").fill("Not/A_Timezone");
  await page.getByRole("button", { name: "Create organization" }).click();

  await expect(page.getByText("Choose a timezone recognized by the database.")).toBeVisible();
  await expect(page.getByLabel("Organization name")).toHaveValue(organizationName);
  await expect(page.getByLabel("IANA timezone")).toHaveValue("Not/A_Timezone");

  await page.getByLabel("IANA timezone").fill(timezone);
  await page.getByRole("button", { name: "Create organization" }).click();

  await expect(page).toHaveURL(/\/dashboard$/);
  await expect(page.locator("header").getByRole("heading", { name: "Operations Command Center" })).toBeVisible();
  await expect(page.getByRole("navigation", { name: "Primary navigation" })
    .getByRole("link", { name: "Organization Settings" })).toBeVisible();
  await expect(page.getByRole("heading", { name: "No current attention required" })).toHaveCount(0);
  await expect(page.getByText("No service attention items are visible for your role right now.")).toBeVisible();
  await expect(page.getByText("No Task follow-up items are visible for your role right now.")).toBeVisible();

  await page.getByRole("navigation", { name: "Primary navigation" })
    .getByRole("link", { name: "Organization Settings" }).click();
  await expect(page).toHaveURL(/\/organizations\/settings$/);
  await expect(page.getByText("Timezone confirmed", { exact: true })).toBeVisible();
  await expect(page.getByLabel("IANA timezone")).toHaveValue(timezone);
});

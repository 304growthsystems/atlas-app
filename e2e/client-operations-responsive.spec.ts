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

async function expectHealthyPage(page: Page) {
  await expect(page.getByRole("main")).toBeVisible();
  await expect(page.getByText("Something went wrong")).toHaveCount(0);
  await expect(page.getByText("Application error")).toHaveCount(0);
  await expect(page.locator("[data-next-error]")).toHaveCount(0);
}

async function expectNoHorizontalViewportOverflow(page: Page) {
  await expect.poll(async () => page.evaluate(() => (
    document.documentElement.scrollWidth <= document.documentElement.clientWidth
  ))).toBe(true);
}

test.describe("Client Operations responsive QA", () => {
  test("Command Center keeps all three attention domains distinct at mobile width", async ({ page }) => {
    await page.setViewportSize({ width: 360, height: 800 });
    await signIn(page);

    const summaryHeading = page.getByRole("heading", {
      level: 1,
      name: "Needs Attention",
    });
    await expect(summaryHeading).toBeVisible();
    const operatorBrief = page.locator("main section").first();
    await expect(operatorBrief.locator("article")).toHaveCount(3);
    await expect(operatorBrief.getByText("Workflow Attention", { exact: true })).toBeVisible();
    await expect(operatorBrief.getByText("Service Operational Attention", { exact: true })).toBeVisible();
    await expect(operatorBrief.getByText("Task Follow-Up", { exact: true })).toBeVisible();
    await expect(page.getByRole("heading", { level: 2, name: "Workflow Attention" })).toBeVisible();
    await expect(page.getByRole("heading", { level: 2, name: "Service Operational Attention" })).toBeVisible();
    await expect(page.getByRole("heading", { level: 2, name: "Task Follow-Up" })).toBeVisible();
    await expect(page.getByText("No service attention items are visible for your role right now.")).toBeVisible();
    await expectHealthyPage(page);
    await expectNoHorizontalViewportOverflow(page);
  });

  test("Client directory is stable and accessible on desktop", async ({ page }) => {
    await page.setViewportSize({ width: 1440, height: 900 });
    await signIn(page);
    await page.goto("/clients");

    await expect(page.getByRole("heading", { level: 1, name: "Clients" })).toBeVisible();
    await expect(page.getByRole("heading", { level: 1 })).toHaveCount(1);
    await expect(page.getByRole("heading", { level: 2, name: "Client directory" })).toBeVisible();
    await expect(page.getByRole("navigation", { name: "Client status" })).toBeVisible();
    await expectHealthyPage(page);
    await expectNoHorizontalViewportOverflow(page);

    await page.keyboard.press("Tab");
    const focusedControl = page.locator(":focus");
    await expect(focusedControl).toBeVisible();
    expect(await focusedControl.evaluate((element) => (
      Number.parseFloat(getComputedStyle(element).outlineWidth)
    ))).toBeGreaterThan(0);
  });

  test("Client directory and available detail hierarchy fit a mobile viewport", async ({ page }) => {
    await page.setViewportSize({ width: 360, height: 800 });
    await signIn(page);
    await page.goto("/clients");

    await expect(page.getByRole("heading", { level: 1, name: "Clients" })).toBeVisible();
    await expectHealthyPage(page);
    await expectNoHorizontalViewportOverflow(page);
    expect(await page.evaluate(() => {
      const ids = [...document.querySelectorAll("[id]")].map((element) => element.id);
      return new Set(ids).size === ids.length;
    })).toBe(true);

    const firstClient = page.getByRole("link", { name: /^Open / }).first();
    if (await firstClient.count() === 0) {
      test.info().annotations.push({
        type: "fixture",
        description: "No disposable Client exists; detail hierarchy checks were not applicable.",
      });
      return;
    }

    await firstClient.click();
    await expect(page.getByRole("heading", { level: 2, name: "Contacts" })).toBeVisible();
    await expect(page.getByRole("heading", { level: 2, name: "Locations" })).toBeVisible();
    await expect(page.getByRole("heading", { level: 2, name: "Services" })).toBeVisible();
    await expectHealthyPage(page);
    await expectNoHorizontalViewportOverflow(page);

    const firstService = page.getByRole("link", { name: /^Open / }).first();
    if (await firstService.count() === 0) return;
    await firstService.click();
    await expect(page.getByRole("heading", { level: 2, name: "Obligations" })).toBeVisible();
    await expectHealthyPage(page);
    await expectNoHorizontalViewportOverflow(page);

    const firstObligation = page.getByRole("link", { name: /^Open / }).first();
    if (await firstObligation.count() === 0) return;
    await firstObligation.click();
    await expect(page.getByRole("heading", { level: 2, name: "Occurrences" })).toBeVisible();
    await expectHealthyPage(page);
    await expectNoHorizontalViewportOverflow(page);
  });

  test("Client directory fits a narrow tablet viewport", async ({ page }) => {
    await page.setViewportSize({ width: 768, height: 900 });
    await signIn(page);
    await page.goto("/clients");

    await expect(page.getByRole("heading", { level: 1, name: "Clients" })).toBeVisible();
    await expectHealthyPage(page);
    await expectNoHorizontalViewportOverflow(page);
  });
});

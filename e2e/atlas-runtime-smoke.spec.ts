import { test, expect, type Page } from "@playwright/test";

const OWNER_EMAIL = process.env.PLAYWRIGHT_LOCAL_OWNER_EMAIL ?? "owner@example.com";
const OWNER_PASSWORD = process.env.PLAYWRIGHT_LOCAL_OWNER_PASSWORD ?? "AtlasDev123!";
const ORGANIZATION_NAME = process.env.PLAYWRIGHT_LOCAL_OWNER_ORGANIZATION ?? "304 Growth Systems";
const ROUTES = [
  { path: "/dashboard", heading: "Operations Command Center", extraCheck: "Authoritative workflow exceptions, service obligations, and Tasks that need intervention now." },
  { path: "/client-home", heading: `Welcome to ${ORGANIZATION_NAME}`, extraCheck: "A plain-language view of what needs attention, what is moving, and what was completed." },
  { path: "/client-service-reports", heading: "Client Service Reports" },
  { path: "/clients", heading: "Clients", extraCheck: "Client directory" },
  { path: "/services", heading: "Service Catalog", extraCheck: "What your Organization offers" },
  { path: "/advertisers", heading: "Advertisers" },
  { path: "/campaigns", heading: "Campaigns" },
  { path: "/artwork", heading: "Artwork" },
  { path: "/payments", heading: "Payments", extraCheck: "Financial management overview" },
  { path: "/tasks", heading: "Tasks", extraCheck: "Organization Work Queue" },
  { path: "/reports", heading: "Reports", extraCheck: "Opportunities by status" },
] as const;

function monitorRuntimeFailures(page: Page) {
  const errors: string[] = [];
  page.on("pageerror", (error) => errors.push(`pageerror:${error.message}`));
  page.on("console", (message) => {
    if (message.type() === "error") {
      errors.push(`console:${message.text()}`);
    }
  });

  page.on("requestfailed", (request) => {
    const errorText = request.failure()?.errorText ?? "unknown";
    if (errorText !== "net::ERR_ABORTED") {
      errors.push(`requestfailed:${errorText}`);
    }
  });

  return errors;
}

async function captureRuntimeFailures(page: Page, route: string) {
  const errors: string[] = [];
  const overlayIndicators = ["Console Error", "Runtime", "ApplicationQueryError", "APPLICATION_QUERY_FAILED"];
  const bodyText = (await page.locator("body").innerText()).toLowerCase();
  if (bodyText.includes("applicationqueryerror") || bodyText.includes("application_query_failed")) {
    errors.push(`overlay:${route}`);
  }

  const overlay = page.locator("[data-next-error]").first();
  if ((await overlay.count()) > 0) {
    errors.push(`overlay:${route}`);
  }

  const bodyTextRaw = await page.locator("body").innerText();
  if (["Application error", "Something went wrong", "An error occurred"].some((text) => bodyTextRaw.includes(text))) {
    errors.push(`overlay:${route}`);
  }

  const errorDialog = page.locator("text=Runtime").first();
  if ((await errorDialog.count()) > 0) {
    errors.push(`overlay:${route}`);
  }

  const nextOverlay = page.locator("text=Console Error").first();
  if ((await nextOverlay.count()) > 0) {
    errors.push(`overlay:${route}`);
  }

  if (overlayIndicators.some((indicator) => bodyTextRaw.includes(indicator))) {
    errors.push(`overlay:${route}`);
  }

  return errors;
}

test("authenticated owner can reach the core workspace routes", async ({ page }) => {
  const runtimeErrors = monitorRuntimeFailures(page);

  await page.goto("/login");
  await expect(page.getByRole("heading", { name: "Sign in to Atlas" })).toBeVisible();

  await page.getByLabel("Email").fill(OWNER_EMAIL);
  await page.getByLabel("Password").fill(OWNER_PASSWORD);
  await page.getByRole("button", { name: "Sign in" }).click();

  await expect(page).toHaveURL(/\/dashboard$/, { timeout: 30_000 });
  await expect(page.locator("header").getByRole("heading", { name: "Operations Command Center" })).toBeVisible();

  const primaryNav = page.getByRole("navigation", { name: "Primary navigation" });
  await expect(primaryNav).toBeVisible();
  for (const linkName of ["Dashboard", "Home", "Service Reports", "Clients", "Services", "Advertisers", "Campaigns", "Artwork", "Payments", "Tasks", "Reports"]) {
    await expect(primaryNav.getByRole("link", { name: linkName, exact: true })).toBeVisible();
  }

  for (const route of ROUTES) {
    await page.goto(route.path);
    await expect(page.getByRole("main").getByRole("heading", { level: 1, name: route.heading }).first()).toBeVisible();
    if ("extraCheck" in route) {
      await expect(page.getByText(route.extraCheck)).toBeVisible();
    }
    await expect(page.getByRole("main")).toBeVisible();
    runtimeErrors.push(...await captureRuntimeFailures(page, route.path));
  }

  const pageErrors = runtimeErrors.filter((message) => message.startsWith("pageerror") || message.startsWith("console") || message.startsWith("requestfailed") || message.startsWith("overlay"));
  expect(pageErrors, pageErrors.join("\n")).toEqual([]);
});

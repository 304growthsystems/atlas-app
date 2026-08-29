import { defineConfig, devices } from "@playwright/test";
import { resolvePreviewAutomationHeaders } from "./scripts/hosted-preview-browser-acceptance.mjs";

const baseURL = process.env.PLAYWRIGHT_BASE_URL ?? "http://127.0.0.1:3001";
const extraHTTPHeaders = resolvePreviewAutomationHeaders(
  process.env.VERCEL_AUTOMATION_BYPASS_SECRET,
);

export default defineConfig({
  testDir: "./e2e",
  timeout: 90_000,
  fullyParallel: false,
  forbidOnly: !!process.env.CI,
  retries: 0,
  workers: 1,
  reporter: [["list"], ["html", { open: "never" }]],
  use: {
    baseURL,
    trace: "retain-on-failure",
    screenshot: "only-on-failure",
    video: "retain-on-failure",
    headless: true,
    extraHTTPHeaders,
  },
  webServer: undefined,
  projects: [
    {
      name: "chromium",
      use: { ...devices["Desktop Chrome"] },
    },
  ],
});

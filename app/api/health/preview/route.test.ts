import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ evaluate: vi.fn(), project: vi.fn() }));
vi.mock("@/lib/hosted-preview-readiness", () => ({
  evaluateHostedPreviewReadiness: mocks.evaluate,
  projectHostedPreviewHealth: mocks.project,
}));

import { GET } from "./route";

describe("hosted-preview health route", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    mocks.project.mockReturnValue({
      status: "ready",
      release: "atlas-controlled-pilot-preview-v1",
      environment: "hosted_preview",
      notificationDelivery: "in_app_only",
      productionReady: false,
    });
  });

  it("returns coarse no-store health for a ready preview", async () => {
    mocks.evaluate.mockResolvedValue({ state: "hosted_preview_ready" });
    const response = await GET();
    expect(response.status).toBe(200);
    expect(response.headers.get("cache-control")).toBe("no-store, max-age=0");
    expect(await response.json()).toEqual({
      status: "ready",
      release: "atlas-controlled-pilot-preview-v1",
      environment: "hosted_preview",
      notificationDelivery: "in_app_only",
      productionReady: false,
    });
  });

  it("coarsens every blocked reason to unavailable", async () => {
    const readiness = {
      state: "blocked",
      checks: [{ code: "service_role", state: "blocked", detail: "private" }],
    };
    mocks.evaluate.mockResolvedValue(readiness);
    mocks.project.mockReturnValue({
      status: "unavailable",
      release: "atlas-controlled-pilot-preview-v1",
      environment: "hosted_preview",
      notificationDelivery: "in_app_only",
      productionReady: false,
    });
    const response = await GET();
    expect(response.status).toBe(503);
    const output = JSON.stringify(await response.json());
    expect(output).not.toContain("service_role");
    expect(output).not.toContain("private");
  });
});

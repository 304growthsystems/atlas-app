import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ getCurrentContext: vi.fn(), rpc: vi.fn() }));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));

import {
  FirstUseReadinessError,
  loadFirstUseReadiness,
} from "@/lib/first-use-readiness";

const detailedRow = {
  setup_state: "action_required",
  projection: "detailed",
  timezone_state: "confirmed",
  has_active_service: true,
  has_active_client: true,
  has_active_client_service: false,
  has_active_obligation: false,
};

beforeEach(() => {
  mocks.rpc.mockReset().mockResolvedValue({ data: [detailedRow], error: null });
  mocks.getCurrentContext.mockReset().mockResolvedValue({
    organizationId: "10000000-0000-4000-8000-000000000001",
    supabase: { rpc: mocks.rpc },
  });
});

describe("first-use readiness", () => {
  it("accepts one internally consistent detailed projection", async () => {
    await expect(loadFirstUseReadiness()).resolves.toEqual({
      setupState: "action_required",
      projection: "detailed",
      timezoneState: "confirmed",
      hasActiveService: true,
      hasActiveClient: true,
      hasActiveClientService: false,
      hasActiveObligation: false,
    });
    expect(mocks.rpc).toHaveBeenCalledWith(
      "get_selected_organization_first_use_readiness",
      { p_org_id: "10000000-0000-4000-8000-000000000001" },
    );
  });

  it("accepts a coarse administrator blocker without hidden domain facts", async () => {
    mocks.rpc.mockResolvedValue({
      data: [{
        setup_state: "administrator_required",
        projection: "coarse",
        timezone_state: null,
        has_active_service: null,
        has_active_client: null,
        has_active_client_service: null,
        has_active_obligation: null,
      }],
      error: null,
    });

    await expect(loadFirstUseReadiness()).resolves.toMatchObject({
      setupState: "administrator_required",
      projection: "coarse",
      hasActiveClient: null,
    });
  });

  it("rejects malformed, extra, and internally inconsistent DTO values", async () => {
    for (const row of [
      { ...detailedRow, private_id: "10000000-0000-4000-8000-000000000999" },
      { ...detailedRow, timezone_state: "Etc/Unknown" },
      { ...detailedRow, setup_state: "operational" },
      { ...detailedRow, has_active_client: 1 },
      { ...detailedRow, has_active_obligation: true },
      {
        ...detailedRow,
        has_active_client: false,
        has_active_client_service: true,
      },
      {
        ...detailedRow,
        projection: "coarse",
        setup_state: "administrator_required",
      },
    ]) {
      mocks.rpc.mockResolvedValueOnce({ data: [row], error: null });
      await expect(loadFirstUseReadiness()).rejects.toBeInstanceOf(
        FirstUseReadinessError,
      );
    }
  });

  it("accepts operational only when every authoritative fact is complete", async () => {
    mocks.rpc.mockResolvedValue({
      data: [{
        ...detailedRow,
        setup_state: "operational",
        has_active_client_service: true,
        has_active_obligation: true,
      }],
      error: null,
    });
    await expect(loadFirstUseReadiness()).resolves.toMatchObject({
      setupState: "operational",
    });
  });

  it("redacts selected-context and database failures", async () => {
    mocks.rpc.mockResolvedValue({ data: null, error: { message: "SQLSTATE private" } });
    const error = await loadFirstUseReadiness().catch((caught) => caught);
    expect(error).toEqual(new FirstUseReadinessError());
    expect(String(error)).not.toContain("SQLSTATE");

    mocks.getCurrentContext.mockRejectedValue(new Error("foreign tenant secret"));
    await expect(loadFirstUseReadiness()).rejects.toEqual(new FirstUseReadinessError());
  });
});

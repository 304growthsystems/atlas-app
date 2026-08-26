import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  rpc: vi.fn(),
  getCurrentContext: vi.fn(),
}));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));

import {
  ManagedSalesFirstUseQueryError,
  loadManagedSalesFirstUse,
} from "@/lib/managed-sales-first-use";

const KEY = `msp1_${"a".repeat(64)}`;
const baseRow = {
  sales_scope_state: "active",
  eligible_owner_state: "ready",
  manual_intake_state: "ready",
  trusted_intake_state: "awaiting_platform_provisioning",
  service_delivery_scope_state: "required",
  lead_received_state: "pending",
  contact_recorded_state: "pending",
  qualification_state: "pending",
  opportunity_conversion_state: "pending",
  client_linkage_state: "pending",
  onboarding_decision_state: "pending",
  service_handoff_state: "locked",
  current_step: "add_first_lead",
  focus_kind: "lead_intake",
  focus_key: null,
  evaluation_complete: true,
};

beforeEach(() => {
  vi.clearAllMocks();
  mocks.getCurrentContext.mockResolvedValue({
    organizationId: "00000000-0000-4000-8000-000000000001",
    supabase: { rpc: mocks.rpc },
  });
  mocks.rpc.mockResolvedValue({ data: [baseRow], error: null });
});

describe("managed Sales first-use loader", () => {
  it("maps one exact authoritative readiness row", async () => {
    await expect(loadManagedSalesFirstUse()).resolves.toEqual({
      salesScopeState: "active",
      eligibleOwnerState: "ready",
      manualIntakeState: "ready",
      trustedIntakeState: "awaiting_platform_provisioning",
      serviceDeliveryScopeState: "required",
      leadReceivedState: "pending",
      contactRecordedState: "pending",
      qualificationState: "pending",
      opportunityConversionState: "pending",
      clientLinkageState: "pending",
      onboardingDecisionState: "pending",
      serviceHandoffState: "locked",
      currentStep: "add_first_lead",
      focusKind: "lead_intake",
      focusKey: null,
      evaluationComplete: true,
    });
    expect(mocks.rpc).toHaveBeenCalledWith("get_managed_sales_first_use", {
      p_org_id: "00000000-0000-4000-8000-000000000001",
    });
  });

  it("accepts a complete path whose accepted outcome needs no Service handoff", async () => {
    mocks.rpc.mockResolvedValueOnce({
      data: [{
        ...baseRow,
        trusted_intake_state: "configured",
        service_delivery_scope_state: "active",
        lead_received_state: "complete",
        contact_recorded_state: "complete",
        qualification_state: "complete",
        opportunity_conversion_state: "complete",
        client_linkage_state: "complete",
        onboarding_decision_state: "complete",
        service_handoff_state: "not_applicable",
        current_step: "complete",
        focus_kind: null,
      }],
      error: null,
    });
    const result = await loadManagedSalesFirstUse();
    expect(result.currentStep).toBe("complete");
    expect(result.serviceHandoffState).toBe("not_applicable");
    expect(result.trustedIntakeState).toBe("configured");
  });

  it("accepts actor-bound Lead and Opportunity focus keys for their exact steps", async () => {
    for (const row of [
      {
        ...baseRow,
        lead_received_state: "complete",
        current_step: "record_first_contact",
        focus_kind: "lead",
        focus_key: KEY,
      },
      {
        ...baseRow,
        lead_received_state: "complete",
        contact_recorded_state: "complete",
        qualification_state: "complete",
        opportunity_conversion_state: "complete",
        current_step: "advance_first_opportunity",
        focus_kind: "opportunity",
        focus_key: KEY,
      },
    ]) {
      mocks.rpc.mockResolvedValueOnce({ data: [row], error: null });
      await expect(loadManagedSalesFirstUse()).resolves.toMatchObject({
        currentStep: row.current_step,
        focusKind: row.focus_kind,
        focusKey: KEY,
      });
    }
  });

  it.each([
    [{ ...baseRow, extra: "internal" }],
    [{ ...baseRow, evaluation_complete: false }],
    [{ ...baseRow, lead_received_state: "pending", contact_recorded_state: "complete" }],
    [{ ...baseRow, onboarding_decision_state: "complete", service_handoff_state: "locked" }],
    [{ ...baseRow, focus_key: KEY }],
    [{ ...baseRow, current_step: "record_first_contact", focus_kind: "lead", focus_key: "raw-id" }],
  ])("rejects malformed or contradictory row %#", async (row) => {
    mocks.rpc.mockResolvedValueOnce({ data: [row], error: null });
    await expect(loadManagedSalesFirstUse()).rejects
      .toBeInstanceOf(ManagedSalesFirstUseQueryError);
  });

  it.each([
    { data: [], error: null },
    { data: [baseRow, baseRow], error: null },
    { data: null, error: null },
    { data: [baseRow], error: { message: "private SQL organization_id" } },
  ])("coarsens rejected or malformed RPC results %#", async (result) => {
    mocks.rpc.mockResolvedValueOnce(result);
    await expect(loadManagedSalesFirstUse()).rejects.toThrow(
      "Managed Sales launch guidance could not be loaded.",
    );
  });
});

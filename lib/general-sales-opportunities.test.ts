import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ context: vi.fn(), rpc: vi.fn() }));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));

import {
  executeCreateGeneralSalesOpportunity,
  executeUpdateGeneralSalesOpportunity,
  generalSalesOpportunityCommandFailure,
  loadGeneralSalesOpportunities,
  loadGeneralSalesOpportunityClients,
  loadGeneralSalesOpportunityOwners,
  loadGeneralSalesOpportunityServices,
} from "./general-sales-opportunities";

const organizationId = "10000000-0000-4000-8000-000000000001";
const operationId = "20000000-0000-4000-8000-000000000001";
const opportunityKey = `msp1_${"a".repeat(64)}`;
const ownerKey = `msp1_${"b".repeat(64)}`;
const clientKey = `msp1_${"c".repeat(64)}`;
const primaryServiceKey = `msp1_${"d".repeat(64)}`;
const additionalServiceKey = `msp1_${"e".repeat(64)}`;

function row(overrides: Record<string, unknown> = {}) {
  return {
    opportunity_key: opportunityKey,
    title: "Website growth retainer",
    party_name: "Atlas Dental",
    opportunity_stage: "qualified",
    owner_name: "Morgan Sales",
    next_action: "Prepare the service proposal",
    next_action_due_at: "2026-08-26T14:30:00Z",
    urgency_code: "upcoming",
    primary_service_name: "Website Care",
    additional_service_count: 1,
    estimated_value_cents: "250000",
    currency: "USD",
    can_view_value: true,
    opportunity_version: 2,
    evaluated_opportunity_count: 1,
    is_truncated: false,
    evaluation_complete: true,
    ...overrides,
  };
}

beforeEach(() => {
  vi.clearAllMocks();
  mocks.context.mockResolvedValue({ organizationId, supabase: { rpc: mocks.rpc } });
});

describe("General Sales opportunity projection", () => {
  it("loads strict opaque owner, Client, and Service options in current context", async () => {
    mocks.rpc
      .mockResolvedValueOnce({ data: [{
        owner_key: ownerKey, owner_name: "Morgan Sales",
        effective_role: "salesperson", is_current_actor: true,
      }], error: null })
      .mockResolvedValueOnce({ data: [{
        client_key: clientKey, client_name: "Atlas Dental",
      }], error: null })
      .mockResolvedValueOnce({ data: [{
        service_key: primaryServiceKey, service_name: "Website Care",
      }], error: null });

    await expect(loadGeneralSalesOpportunityOwners()).resolves.toEqual([{
      ownerKey, ownerName: "Morgan Sales", effectiveRole: "salesperson", isCurrentActor: true,
    }]);
    await expect(loadGeneralSalesOpportunityClients()).resolves.toEqual([{
      clientKey, clientName: "Atlas Dental",
    }]);
    await expect(loadGeneralSalesOpportunityServices()).resolves.toEqual([{
      serviceKey: primaryServiceKey, serviceName: "Website Care",
    }]);
    expect(mocks.rpc.mock.calls.map((call) => call[1])).toEqual([
      { p_org_id: organizationId },
      { p_org_id: organizationId },
      { p_org_id: organizationId },
    ]);
  });

  it("parses canonical bigint value strings and complete metadata", async () => {
    mocks.rpc.mockResolvedValue({ data: [row()], error: null });
    await expect(loadGeneralSalesOpportunities()).resolves.toEqual({
      opportunities: [{
        opportunityKey,
        title: "Website growth retainer",
        partyName: "Atlas Dental",
        stage: "qualified",
        ownerName: "Morgan Sales",
        nextAction: "Prepare the service proposal",
        nextActionDueAt: "2026-08-26T14:30:00Z",
        urgency: "upcoming",
        primaryServiceName: "Website Care",
        additionalServiceCount: 1,
        estimatedValueCents: "250000",
        currency: "USD",
        canViewValue: true,
        version: 2,
      }],
      evaluatedOpportunityCount: 1,
      isTruncated: false,
      evaluationComplete: true,
    });
    expect(mocks.rpc).toHaveBeenCalledWith("get_general_sales_opportunities", {
      p_org_id: organizationId, p_limit: 100,
    });
  });

  it("accepts only the explicit all-null empty sentinel", async () => {
    const sentinel = Object.fromEntries(Object.keys(row()).map((key) => [key, null]));
    Object.assign(sentinel, {
      evaluated_opportunity_count: 0, is_truncated: false, evaluation_complete: true,
    });
    mocks.rpc.mockResolvedValue({ data: [sentinel], error: null });
    await expect(loadGeneralSalesOpportunities()).resolves.toEqual({
      opportunities: [], evaluatedOpportunityCount: 0,
      isTruncated: false, evaluationComplete: true,
    });
  });

  it.each([
    ["extra DTO field", { ...row(), organization_id: organizationId }],
    ["raw UUID", row({ party_name: organizationId })],
    ["internal key", row({ title: opportunityKey })],
    ["secret", row({ next_action: "password=private" })],
    ["payment card", row({ next_action: "4111 1111 1111 1111" })],
    ["numeric value", row({ estimated_value_cents: 250000 })],
    ["noncanonical value", row({ estimated_value_cents: "0250000" })],
    ["out-of-range value", row({ estimated_value_cents: "9223372036854775808" })],
    ["unauthorized value", row({ can_view_value: false })],
    ["currency without value", row({ estimated_value_cents: null })],
    ["active without action", row({ next_action: null, next_action_due_at: null })],
    ["active without due timestamp", row({ next_action_due_at: null })],
    ["terminal with active urgency", row({ opportunity_stage: "won" })],
    ["truncated complete claim", row({ evaluated_opportunity_count: 201, is_truncated: true })],
  ])("fails closed on %s", async (_label, unsafeRow) => {
    mocks.rpc.mockResolvedValue({ data: [unsafeRow], error: null });
    await expect(loadGeneralSalesOpportunities()).rejects.toThrow(
      "General Sales opportunities could not be loaded",
    );
  });

  it("rejects malformed option DTOs and duplicate opaque keys", async () => {
    mocks.rpc.mockResolvedValue({ data: [
      { client_key: clientKey, client_name: "Atlas Dental" },
      { client_key: clientKey, client_name: "Second Client" },
    ], error: null });
    await expect(loadGeneralSalesOpportunityClients()).rejects.toThrow(
      "General Sales opportunities could not be loaded",
    );

    mocks.rpc.mockResolvedValue({ data: [{
      service_key: primaryServiceKey, service_name: "Website Care", service_id: organizationId,
    }], error: null });
    await expect(loadGeneralSalesOpportunityServices()).rejects.toThrow(
      "General Sales opportunities could not be loaded",
    );
  });
});

describe("General Sales opportunity commands", () => {
  it("sends the exact create RPC and returns replay evidence", async () => {
    mocks.rpc.mockResolvedValue({ data: [{
      opportunity_key: opportunityKey, opportunity_stage: "new",
      opportunity_version: 1, replayed: true,
    }], error: null });
    await expect(executeCreateGeneralSalesOpportunity({
      operationId,
      title: "Website growth retainer",
      sourceType: "referral",
      clientKey,
      prospectName: null,
      ownerKey,
      nextAction: "Schedule discovery",
      nextActionDueAt: "2026-08-26T14:30:00Z",
      estimatedValueCents: "250000",
      currency: "USD",
      primaryServiceKey,
      additionalServiceKeys: [additionalServiceKey],
    })).resolves.toEqual({
      opportunityKey, stage: "new", version: 1, replayed: true,
    });
    expect(mocks.rpc).toHaveBeenCalledWith("create_general_sales_opportunity", {
      p_org_id: organizationId,
      p_operation_id: operationId,
      p_title: "Website growth retainer",
      p_source_type: "referral",
      p_client_key: clientKey,
      p_prospect_name: null,
      p_owner_key: ownerKey,
      p_next_action: "Schedule discovery",
      p_next_action_due_at: "2026-08-26T14:30:00Z",
      p_estimated_value_cents: "250000",
      p_currency: "USD",
      p_primary_service_key: primaryServiceKey,
      p_additional_service_keys: [additionalServiceKey],
    });
  });

  it("sends stale-version evidence and validates the exact update snapshot", async () => {
    mocks.rpc.mockResolvedValue({ data: [{
      opportunity_key: opportunityKey, opportunity_stage: "proposal",
      opportunity_version: 3, replayed: false,
    }], error: null });
    await expect(executeUpdateGeneralSalesOpportunity({
      opportunityKey, operationId, expectedVersion: 2, targetStage: "proposal", ownerKey,
      nextAction: "Send proposal", nextActionDueAt: "2026-08-27T15:00:00Z",
    })).resolves.toEqual({
      opportunityKey, stage: "proposal", version: 3, replayed: false,
    });
    expect(mocks.rpc).toHaveBeenCalledWith("update_general_sales_opportunity", {
      p_org_id: organizationId,
      p_opportunity_key: opportunityKey,
      p_operation_id: operationId,
      p_expected_version: 2,
      p_target_stage: "proposal",
      p_owner_key: ownerKey,
      p_next_action: "Send proposal",
      p_next_action_due_at: "2026-08-27T15:00:00Z",
    });
  });

  it("rejects malformed command rows and coarsens unsafe errors", async () => {
    mocks.rpc.mockResolvedValue({ data: [{
      opportunity_key: opportunityKey, opportunity_stage: "new",
      opportunity_version: 1, replayed: false, operation_id: operationId,
    }], error: null });
    await expect(executeCreateGeneralSalesOpportunity({
      operationId, title: "A", sourceType: "manual", clientKey,
      prospectName: null, ownerKey, nextAction: "B",
      nextActionDueAt: "2026-08-26T14:30:00Z", estimatedValueCents: null,
      currency: null, primaryServiceKey: null, additionalServiceKeys: [],
    })).rejects.toThrow("General Sales opportunities could not be loaded");

    expect(generalSalesOpportunityCommandFailure({
      message: "GENERAL_SALES_OPPORTUNITY_STALE_VERSION private SQL",
    })).toBe("GENERAL_SALES_OPPORTUNITY_STALE_VERSION");
    expect(generalSalesOpportunityCommandFailure({
      message: "GENERAL_SALES_OPERATION_CONFLICT private fingerprint",
    })).toBe("GENERAL_SALES_OPPORTUNITY_OPERATION_CONFLICT");
    expect(generalSalesOpportunityCommandFailure({
      message: `operation_id=${operationId} SQLSTATE XX000`,
    })).toBe("GENERAL_SALES_OPPORTUNITY_COMMAND_FAILED");
  });
});

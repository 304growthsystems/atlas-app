import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ context: vi.fn(), rpc: vi.fn() }));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));

import {
  executeConvertManagedLead,
  executeCreateManagedLead,
  executeRecordManagedLeadAttempt,
  loadManagedLeadAssignees,
  loadManagedLeads,
  managedLeadCommandFailure,
} from "./managed-leads";

const organizationId = "10000000-0000-4000-8000-000000000001";
const operationId = "20000000-0000-4000-8000-000000000001";
const key = `msp1_${"a".repeat(64)}`;
const assigneeKey = `msp1_${"b".repeat(64)}`;
const ownerKey = `msp1_${"c".repeat(64)}`;
const serviceKey = `msp1_${"d".repeat(64)}`;
const opportunityKey = `msp1_${"e".repeat(64)}`;

function leadRow(overrides: Record<string, unknown> = {}) {
  return {
    lead_key: key,
    business_name: "Atlas Dental",
    contact_name: "Morgan Lee",
    contact_email: "morgan@example.com",
    contact_phone: null,
    source_label: "Client referral",
    context_note: "Asked about ongoing website support.",
    lead_stage: "new",
    assigned_operator_name: "Pat Operator",
    next_follow_up_on: "2026-08-25",
    lead_version: 1,
    contact_attempt_count: 0,
    last_contact_attempt_at: null,
    urgency_code: "upcoming",
    evaluated_lead_count: 1,
    is_truncated: false,
    evaluation_complete: true,
    ...overrides,
  };
}

beforeEach(() => {
  vi.clearAllMocks();
  mocks.context.mockResolvedValue({
    organizationId,
    supabase: { rpc: mocks.rpc },
  });
});

describe("managed leads projection", () => {
  it("parses opaque assignees and bounded complete lead evidence", async () => {
    mocks.rpc
      .mockResolvedValueOnce({ data: [{
        assignee_key: assigneeKey,
        assignee_name: "Pat Operator",
        effective_role: "salesperson",
        is_current_actor: true,
      }], error: null })
      .mockResolvedValueOnce({ data: [leadRow()], error: null });

    await expect(loadManagedLeadAssignees()).resolves.toEqual([{
      assigneeKey,
      assigneeName: "Pat Operator",
      effectiveRole: "salesperson",
      isCurrentActor: true,
    }]);
    await expect(loadManagedLeads()).resolves.toEqual({
      leads: [expect.objectContaining({
        leadKey: key,
        businessName: "Atlas Dental",
        version: 1,
        urgency: "upcoming",
      })],
      evaluatedLeadCount: 1,
      isTruncated: false,
      evaluationComplete: true,
    });
  });

  it("accepts a sentinel only as an explicit complete or incomplete zero evaluation", async () => {
    const sentinel = Object.fromEntries(Object.keys(leadRow()).map((name) => [name, null]));
    Object.assign(sentinel, {
      evaluated_lead_count: 0,
      is_truncated: false,
      evaluation_complete: true,
    });
    mocks.rpc.mockResolvedValue({ data: [sentinel], error: null });
    await expect(loadManagedLeads()).resolves.toEqual({
      leads: [], evaluatedLeadCount: 0, isTruncated: false, evaluationComplete: true,
    });
  });

  it("parses converted Leads as terminal closed rows", async () => {
    mocks.rpc.mockResolvedValue({ data: [leadRow({
      lead_stage: "converted",
      next_follow_up_on: null,
      urgency_code: "closed",
      lead_version: 3,
    })], error: null });
    await expect(loadManagedLeads()).resolves.toMatchObject({
      leads: [{ stage: "converted", urgency: "closed", nextFollowUpOn: null }],
    });
  });

  it.each([
    ["extra database field", { ...leadRow(), organization_id: organizationId }],
    ["raw UUID in presentation", leadRow({ business_name: organizationId })],
    ["malformed opaque key", leadRow({ lead_key: "msp1_bad" })],
    ["inconsistent closed follow-up", leadRow({ lead_stage: "closed_won" })],
    ["unconfirmed complete claim", leadRow({ evaluation_complete: true, is_truncated: true })],
  ])("fails closed on %s", async (_label, row) => {
    mocks.rpc.mockResolvedValue({ data: [row], error: null });
    await expect(loadManagedLeads()).rejects.toThrow("Managed leads could not be loaded");
  });

  it("executes create with the exact authoritative command and verifies replay", async () => {
    mocks.rpc.mockResolvedValue({ data: [{
      lead_key: key, lead_stage: "new", lead_version: 1, replayed: true,
    }], error: null });
    await expect(executeCreateManagedLead({
      assigneeKey,
      businessName: "Atlas Dental",
      contactName: "Morgan Lee",
      contactEmail: "morgan@example.com",
      contactPhone: null,
      sourceLabel: "Referral",
      contextNote: null,
      nextFollowUpOn: "2026-08-25",
      operationId,
    })).resolves.toEqual({ leadKey: key, stage: "new", version: 1, replayed: true });
    expect(mocks.rpc).toHaveBeenCalledWith("create_managed_lead", {
      p_org_id: organizationId,
      p_assignee_key: assigneeKey,
      p_business_name: "Atlas Dental",
      p_contact_name: "Morgan Lee",
      p_contact_email: "morgan@example.com",
      p_contact_phone: null,
      p_source_label: "Referral",
      p_context_note: null,
      p_next_follow_up_on: "2026-08-25",
      p_operation_id: operationId,
    });
  });

  it("executes an attempt with stale evidence and the expected resulting stage", async () => {
    mocks.rpc.mockResolvedValue({ data: [{
      lead_key: key, lead_stage: "follow_up", lead_version: 2, replayed: false,
    }], error: null });
    await expect(executeRecordManagedLeadAttempt({
      leadKey: key,
      channel: "phone",
      outcome: "left_message",
      summary: "Left a voicemail with the next step.",
      resultingStage: "follow_up",
      nextFollowUpOn: "2026-08-26",
      operationId,
      expectedVersion: 1,
    })).resolves.toMatchObject({ stage: "follow_up", version: 2, replayed: false });
    expect(mocks.rpc).toHaveBeenCalledWith(
      "record_managed_lead_contact_attempt",
      expect.objectContaining({ p_expected_version: 1, p_resulting_stage: "follow_up" }),
    );
  });

  it("executes conversion with exact authority inputs and verifies replay evidence", async () => {
    mocks.rpc.mockResolvedValue({ data: [{
      lead_key: key,
      lead_stage: "converted",
      lead_version: 3,
      opportunity_key: opportunityKey,
      opportunity_stage: "new",
      opportunity_version: 1,
      replayed: true,
    }], error: null });
    await expect(executeConvertManagedLead({
      leadKey: key,
      operationId,
      expectedVersion: 2,
      ownerKey,
      nextAction: "Review the proposal.",
      nextActionDueAt: "2026-08-28T14:00:00.000Z",
      estimatedValueCents: "250000",
      currency: "USD",
      primaryServiceKey: serviceKey,
      additionalServiceKeys: [],
    })).resolves.toEqual({
      leadKey: key,
      leadStage: "converted",
      leadVersion: 3,
      opportunityKey,
      opportunityStage: "new",
      opportunityVersion: 1,
      replayed: true,
    });
    expect(mocks.rpc).toHaveBeenCalledWith(
      "convert_managed_lead_to_general_sales_opportunity",
      {
        p_org_id: organizationId,
        p_lead_key: key,
        p_operation_id: operationId,
        p_expected_version: 2,
        p_owner_key: ownerKey,
        p_next_action: "Review the proposal.",
        p_next_action_due_at: "2026-08-28T14:00:00.000Z",
        p_estimated_value_cents: "250000",
        p_currency: "USD",
        p_primary_service_key: serviceKey,
        p_additional_service_keys: [],
      },
    );
  });

  it("fails closed on malformed conversion evidence and preserves database failures", async () => {
    const input = {
      leadKey: key, operationId, expectedVersion: 2, ownerKey,
      nextAction: "Review the proposal.",
      nextActionDueAt: "2026-08-28T14:00:00.000Z",
      estimatedValueCents: null, currency: null, primaryServiceKey: null,
      additionalServiceKeys: [],
    };
    mocks.rpc.mockResolvedValueOnce({ data: [{
      lead_key: key, lead_stage: "converted", lead_version: 3,
      opportunity_key: opportunityKey, opportunity_stage: "new",
      opportunity_version: 2, replayed: false,
    }], error: null });
    await expect(executeConvertManagedLead(input)).rejects.toThrow(
      "Managed leads could not be loaded",
    );

    const stale = { message: "MANAGED_LEAD_STALE_VERSION private SQL" };
    mocks.rpc.mockResolvedValueOnce({ data: null, error: stale });
    await expect(executeConvertManagedLead(input)).rejects.toBe(stale);
  });

  it("rejects malformed command snapshots and redacts unknown failures", async () => {
    mocks.rpc.mockResolvedValue({ data: [{
      lead_key: key, lead_stage: "new", lead_version: 1,
      replayed: false, operation_id: operationId,
    }], error: null });
    await expect(executeCreateManagedLead({
      assigneeKey, businessName: "A", contactName: "B",
      contactEmail: "b@example.com", contactPhone: null,
      sourceLabel: "Referral", contextNote: null,
      nextFollowUpOn: "2026-08-25", operationId,
    })).rejects.toThrow("Managed leads could not be loaded");
    expect(managedLeadCommandFailure({ message: "MANAGED_LEAD_STALE_VERSION private SQL" }))
      .toBe("MANAGED_LEAD_STALE_VERSION");
    expect(managedLeadCommandFailure({
      message: "MANAGED_LEAD_CONVERSION_INVALID_INPUT private SQL",
    })).toBe("MANAGED_LEAD_INVALID_INPUT");
    expect(managedLeadCommandFailure({
      message: "MANAGED_LEAD_CONVERSION_OPERATION_CONFLICT private SQL",
    })).toBe("MANAGED_LEAD_OPERATION_CONFLICT");
    expect(managedLeadCommandFailure({
      message: "MANAGED_LEAD_CONVERSION_REQUIRES_QUALIFIED private SQL",
    })).toBe("MANAGED_LEAD_INVALID_TRANSITION");
    expect(managedLeadCommandFailure({ message: `operation_id=${operationId} SQLSTATE XX000` }))
      .toBe("MANAGED_LEAD_COMMAND_FAILED");
  });
});

import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ context: vi.fn(), rpc: vi.fn() }));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));

import { loadManagedLeadDetail } from "./managed-lead-detail";

const organizationId = "10000000-0000-4000-8000-000000000001";
const leadKey = `msp1_${"a".repeat(64)}`;
const attemptKey = `msp1_${"b".repeat(64)}`;

function row(overrides: Record<string, unknown> = {}) {
  return {
    lead_key: leadKey,
    viewer_kind: "provider",
    business_name: "Atlas Dental",
    contact_name: "Morgan Lee",
    contact_email: "morgan@example.com",
    contact_phone: null,
    source_label: "Client referral",
    context_note: "Requested ongoing website support.",
    lead_stage: "follow_up",
    assigned_operator_name: "Pat Operator",
    next_follow_up_on: "2026-08-28",
    created_at: "2026-08-24T14:00:00.000Z",
    updated_at: "2026-08-24T16:00:00.000Z",
    organization_timezone: "America/New_York",
    attempt_key: attemptKey,
    attempt_channel: "email",
    attempt_outcome: "email_sent",
    attempt_summary: "Sent the service outline.",
    resulting_stage: "follow_up",
    attempt_next_follow_up_on: "2026-08-28",
    attempted_at: "2026-08-24T15:00:00.000Z",
    recorded_by_name: "Pat Operator",
    evaluated_attempt_count: 1,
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
describe("managed lead detail projection", () => {
  it("parses the exact provider projection and bounded immutable evidence", async () => {
    mocks.rpc.mockResolvedValue({ data: [row()], error: null });
    await expect(loadManagedLeadDetail(leadKey, 25)).resolves.toEqual({
      lead: expect.objectContaining({
        leadKey,
        viewer: "provider",
        businessName: "Atlas Dental",
        contextNote: "Requested ongoing website support.",
      }),
      attempts: [expect.objectContaining({
        attemptKey,
        summary: "Sent the service outline.",
        recordedByName: "Pat Operator",
      })],
      evaluatedAttemptCount: 1,
      isTruncated: false,
      evaluationComplete: true,
    });
    expect(mocks.rpc).toHaveBeenCalledWith("get_managed_lead_detail", {
      p_org_id: organizationId,
      p_lead_key: leadKey,
      p_attempt_limit: 25,
    });
  });

  it("accepts only the safe direct Client projection", async () => {
    mocks.rpc.mockResolvedValue({ data: [row({
      viewer_kind: "client",
      context_note: null,
      assigned_operator_name: "304 team",
      attempt_summary: null,
      recorded_by_name: "304 team",
    })], error: null });
    const snapshot = await loadManagedLeadDetail(leadKey);
    expect(snapshot?.lead).toMatchObject({ viewer: "client", contextNote: null, assignedOperatorName: "304 team" });
    expect(snapshot?.attempts[0]).toMatchObject({ summary: null, recordedByName: "304 team" });
  });

  it("accepts one explicit zero-attempt sentinel", async () => {
    const sentinel = row({
      attempt_key: null,
      attempt_channel: null,
      attempt_outcome: null,
      attempt_summary: null,
      resulting_stage: null,
      attempt_next_follow_up_on: null,
      attempted_at: null,
      recorded_by_name: null,
      evaluated_attempt_count: 0,
    });
    mocks.rpc.mockResolvedValue({ data: [sentinel], error: null });
    await expect(loadManagedLeadDetail(leadKey)).resolves.toMatchObject({
      attempts: [], evaluatedAttemptCount: 0, isTruncated: false, evaluationComplete: true,
    });
  });

  it("parses a converted Lead as terminal while preserving prior attempt evidence", async () => {
    mocks.rpc.mockResolvedValue({ data: [row({
      lead_stage: "converted",
      next_follow_up_on: null,
    })], error: null });
    await expect(loadManagedLeadDetail(leadKey)).resolves.toMatchObject({
      lead: { stage: "converted", nextFollowUpOn: null },
      attempts: [{ resultingStage: "follow_up" }],
    });
  });

  it.each([
    ["extra database field", { ...row(), organization_id: organizationId }],
    ["raw UUID in presentation", row({ business_name: organizationId })],
    ["provider data in Client view", row({ viewer_kind: "client" })],
    ["new stage as attempt result", row({ resulting_stage: "new" })],
    ["false complete claim", row({ organization_timezone: null })],
    ["bad attempt key", row({ attempt_key: "msp1_bad" })],
    ["conversion presented as contact attempt", row({
      resulting_stage: "converted", attempt_next_follow_up_on: null,
    })],
  ])("fails closed on %s", async (_label, value) => {
    mocks.rpc.mockResolvedValue({ data: [value], error: null });
    await expect(loadManagedLeadDetail(leadKey)).rejects.toThrow("Managed lead detail could not be loaded");
  });

  it("rejects duplicate or non-newest-first attempt evidence", async () => {
    mocks.rpc.mockResolvedValue({ data: [
      row({ evaluated_attempt_count: 2 }),
      row({ evaluated_attempt_count: 2, attempted_at: "2026-08-24T16:00:00.000Z" }),
    ], error: null });
    await expect(loadManagedLeadDetail(leadKey)).rejects.toThrow("Managed lead detail could not be loaded");
  });

  it("returns null for an inaccessible key and coarsens database failures", async () => {
    mocks.rpc.mockResolvedValueOnce({ data: [], error: null });
    await expect(loadManagedLeadDetail(leadKey)).resolves.toBeNull();
    mocks.rpc.mockResolvedValueOnce({ data: null, error: { message: "private SQLSTATE and relationship_id" } });
    await expect(loadManagedLeadDetail(leadKey)).rejects.toThrow("Managed lead detail could not be loaded");
  });

  it("rejects malformed route input before resolving authority", async () => {
    await expect(loadManagedLeadDetail("msp1_bad")).rejects.toThrow("Managed lead detail could not be loaded");
    expect(mocks.context).not.toHaveBeenCalled();
  });
});

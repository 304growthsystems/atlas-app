import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  create: vi.fn(), attempt: vi.fn(), convert: vi.fn(), revalidate: vi.fn(),
}));
vi.mock("server-only", () => ({}));
vi.mock("next/cache", () => ({ revalidatePath: mocks.revalidate }));
vi.mock("@/lib/managed-leads", async (importOriginal) => ({
  ...await importOriginal<typeof import("@/lib/managed-leads")>(),
  executeCreateManagedLead: mocks.create,
  executeRecordManagedLeadAttempt: mocks.attempt,
  executeConvertManagedLead: mocks.convert,
}));

import {
  convertManagedLeadToOpportunityAction,
  createManagedLeadAction,
  recordManagedLeadAttemptAction,
} from "./managed-lead-actions";

const key = `msp1_${"a".repeat(64)}`;
const assigneeKey = `msp1_${"b".repeat(64)}`;
const ownerKey = `msp1_${"c".repeat(64)}`;
const serviceKey = `msp1_${"d".repeat(64)}`;
const opportunityKey = `msp1_${"e".repeat(64)}`;
const operationId = "20000000-0000-4000-8000-000000000001";
const createInput = {
  assigneeKey,
  businessName: "Atlas Dental",
  contactName: "Morgan Lee",
  contactEmail: "morgan@example.com",
  contactPhone: null,
  sourceLabel: "Referral",
  contextNote: "Asked about ongoing website support.",
  nextFollowUpOn: "2026-08-25",
  operationId,
};

beforeEach(() => {
  vi.clearAllMocks();
  mocks.create.mockResolvedValue({ leadKey: key, stage: "new", version: 1, replayed: false });
  mocks.attempt.mockResolvedValue({ leadKey: key, stage: "follow_up", version: 2, replayed: false });
  mocks.convert.mockResolvedValue({
    leadKey: key,
    leadStage: "converted",
    leadVersion: 3,
    opportunityKey,
    opportunityStage: "new",
    opportunityVersion: 1,
    replayed: false,
  });
});

describe("managed lead actions", () => {
  it("normalizes safe fields and sends only the narrow create command", async () => {
    await expect(createManagedLeadAction({
      ...createInput,
      businessName: "  Atlas \u212B Dental  ",
      contactEmail: "MORGAN@EXAMPLE.COM",
    })).resolves.toMatchObject({ ok: true, lead: { stage: "new" } });
    expect(mocks.create).toHaveBeenCalledWith({
      ...createInput,
      businessName: "Atlas \u00c5 Dental",
      contactEmail: "morgan@example.com",
    });
    expect(mocks.revalidate).toHaveBeenCalledWith("/managed-leads");
  });

  it("counts normalized Unicode code points for bounded notes", async () => {
    await expect(createManagedLeadAction({
      ...createInput, contextNote: "\ud83d\ude80".repeat(2_000),
    })).resolves.toMatchObject({ ok: true });
    expect(mocks.create).toHaveBeenCalledOnce();

    vi.clearAllMocks();
    await expect(createManagedLeadAction({
      ...createInput, contextNote: "\ud83d\ude80".repeat(2_001),
    })).resolves.toEqual({ ok: false, code: "MANAGED_LEAD_INVALID_INPUT" });
    expect(mocks.create).not.toHaveBeenCalled();
  });

  it.each([
    ["missing contact", { ...createInput, contactEmail: null, contactPhone: null }],
    ["unsafe note", { ...createInput, contextNote: "password=do-not-store" }],
    ["payment card", { ...createInput, contextNote: "4111 1111 1111 1111" }],
    ["format control", { ...createInput, businessName: "Atlas\u200bDental" }],
    ["authority injection", { ...createInput, actorRole: "owner" }],
    ["raw assignee", { ...createInput, assigneeKey: operationId }],
  ])("rejects %s without invoking authority", async (_label, input) => {
    await expect(createManagedLeadAction(input)).resolves.toEqual({
      ok: false, code: "MANAGED_LEAD_INVALID_INPUT",
    });
    expect(mocks.create).not.toHaveBeenCalled();
  });

  it("records contact evidence with exact stale version and nullable terminal follow-up", async () => {
    await expect(recordManagedLeadAttemptAction({
      leadKey: key,
      channel: "phone",
      outcome: "connected",
      summary: "  Discussed the next service step.  ",
      resultingStage: "closed_won",
      nextFollowUpOn: null,
      operationId,
      expectedVersion: 1,
    })).resolves.toMatchObject({ ok: true, lead: { version: 2 } });
    expect(mocks.attempt).toHaveBeenCalledWith({
      leadKey: key,
      channel: "phone",
      outcome: "connected",
      summary: "Discussed the next service step.",
      resultingStage: "closed_won",
      nextFollowUpOn: null,
      operationId,
      expectedVersion: 1,
    });
  });

  it("rejects active stages without follow-up and terminal stages with one", async () => {
    const base = {
      leadKey: key, channel: "email", outcome: "email_sent",
      summary: "Sent a concise follow-up.", operationId, expectedVersion: 1,
    };
    await expect(recordManagedLeadAttemptAction({
      ...base, resultingStage: "follow_up", nextFollowUpOn: null,
    })).resolves.toEqual({ ok: false, code: "MANAGED_LEAD_INVALID_INPUT" });
    await expect(recordManagedLeadAttemptAction({
      ...base, resultingStage: "closed_lost", nextFollowUpOn: "2026-08-26",
    })).resolves.toEqual({ ok: false, code: "MANAGED_LEAD_INVALID_INPUT" });
    expect(mocks.attempt).not.toHaveBeenCalled();
  });

  it("preserves known stale/replay errors and safely redacts unknown details", async () => {
    mocks.attempt.mockRejectedValueOnce(new Error("MANAGED_LEAD_STALE_VERSION private SQL"));
    const input = {
      leadKey: key, channel: "email", outcome: "email_sent",
      summary: "Sent follow-up.", resultingStage: "follow_up",
      nextFollowUpOn: "2026-08-26", operationId, expectedVersion: 1,
    };
    await expect(recordManagedLeadAttemptAction(input)).resolves.toEqual({
      ok: false, code: "MANAGED_LEAD_STALE_VERSION",
    });
    mocks.attempt.mockRejectedValueOnce(new Error(`operation_id ${operationId} SQLSTATE XX000`));
    await expect(recordManagedLeadAttemptAction(input)).resolves.toEqual({
      ok: false, code: "MANAGED_LEAD_COMMAND_FAILED",
    });
    expect(mocks.revalidate).not.toHaveBeenCalled();
  });

  it("normalizes and submits the exact conversion command", async () => {
    await expect(convertManagedLeadToOpportunityAction({
      leadKey: key,
      operationId,
      expectedVersion: 2,
      ownerKey,
      nextAction: "  Review \u212B proposal  ",
      nextActionDueAt: "2026-08-28T14:00:00.000Z",
      estimatedValueCents: "250000",
      currency: "USD",
      primaryServiceKey: serviceKey,
      additionalServiceKeys: [],
    })).resolves.toMatchObject({
      ok: true,
      conversion: { leadStage: "converted", opportunityStage: "new" },
    });
    expect(mocks.convert).toHaveBeenCalledWith({
      leadKey: key,
      operationId,
      expectedVersion: 2,
      ownerKey,
      nextAction: "Review \u00c5 proposal",
      nextActionDueAt: "2026-08-28T14:00:00.000Z",
      estimatedValueCents: "250000",
      currency: "USD",
      primaryServiceKey: serviceKey,
      additionalServiceKeys: [],
    });
    expect(mocks.revalidate).toHaveBeenCalledWith("/managed-leads");
    expect(mocks.revalidate).toHaveBeenCalledWith("/sales-opportunities");
  });

  it("counts normalized Unicode code points in conversion next actions", async () => {
    const base = {
      leadKey: key, operationId, expectedVersion: 2, ownerKey,
      nextActionDueAt: "2026-08-28T14:00:00.000Z",
      estimatedValueCents: null, currency: null, primaryServiceKey: null,
      additionalServiceKeys: [],
    };
    await expect(convertManagedLeadToOpportunityAction({
      ...base, nextAction: "\ud83d\ude80".repeat(500),
    })).resolves.toMatchObject({ ok: true });
    expect(mocks.convert).toHaveBeenCalledOnce();

    vi.clearAllMocks();
    await expect(convertManagedLeadToOpportunityAction({
      ...base, nextAction: "\ud83d\ude80".repeat(501),
    })).resolves.toEqual({ ok: false, code: "MANAGED_LEAD_INVALID_INPUT" });
    expect(mocks.convert).not.toHaveBeenCalled();
  });

  it.each([
    ["raw owner UUID", { ownerKey: operationId }],
    ["invalid timestamp", { nextActionDueAt: "2026-08-28T14:00" }],
    ["numeric value", { estimatedValueCents: 250000 }],
    ["missing currency", { estimatedValueCents: "250000", currency: null }],
    ["currency without value", { estimatedValueCents: null, currency: "USD" }],
    ["duplicate Service", { additionalServiceKeys: [serviceKey, serviceKey] }],
    ["primary duplicated", { primaryServiceKey: serviceKey, additionalServiceKeys: [serviceKey] }],
    ["authority injection", { actorRole: "owner" }],
  ])("rejects conversion %s before invoking authority", async (_label, overrides) => {
    await expect(convertManagedLeadToOpportunityAction({
      leadKey: key, operationId, expectedVersion: 2, ownerKey,
      nextAction: "Review the proposal.",
      nextActionDueAt: "2026-08-28T14:00:00.000Z",
      estimatedValueCents: null, currency: null, primaryServiceKey: null,
      additionalServiceKeys: [],
      ...overrides,
    })).resolves.toEqual({ ok: false, code: "MANAGED_LEAD_INVALID_INPUT" });
    expect(mocks.convert).not.toHaveBeenCalled();
  });

  it("preserves conversion replay evidence and safely coarsens stale and unknown failures", async () => {
    const input = {
      leadKey: key, operationId, expectedVersion: 2, ownerKey,
      nextAction: "Review the proposal.",
      nextActionDueAt: "2026-08-28T14:00:00.000Z",
      estimatedValueCents: null, currency: null, primaryServiceKey: null,
      additionalServiceKeys: [],
    };
    mocks.convert.mockResolvedValueOnce({
      leadKey: key, leadStage: "converted", leadVersion: 3,
      opportunityKey, opportunityStage: "new", opportunityVersion: 1,
      replayed: true,
    });
    await expect(convertManagedLeadToOpportunityAction(input)).resolves.toMatchObject({
      ok: true, conversion: { replayed: true },
    });

    mocks.convert.mockRejectedValueOnce(new Error(
      "MANAGED_LEAD_CONVERSION_STALE_VERSION private SQL",
    ));
    await expect(convertManagedLeadToOpportunityAction(input)).resolves.toEqual({
      ok: false, code: "MANAGED_LEAD_STALE_VERSION",
    });
    mocks.convert.mockRejectedValueOnce(new Error(
      "MANAGED_LEAD_CONVERSION_OPERATION_CONFLICT private SQL",
    ));
    await expect(convertManagedLeadToOpportunityAction(input)).resolves.toEqual({
      ok: false, code: "MANAGED_LEAD_OPERATION_CONFLICT",
    });
    mocks.convert.mockRejectedValueOnce(new Error(
      "MANAGED_LEAD_CONVERSION_REQUIRES_QUALIFIED private SQL",
    ));
    await expect(convertManagedLeadToOpportunityAction(input)).resolves.toEqual({
      ok: false, code: "MANAGED_LEAD_INVALID_TRANSITION",
    });
    mocks.convert.mockRejectedValueOnce(new Error(`operation_id ${operationId} SQLSTATE XX000`));
    await expect(convertManagedLeadToOpportunityAction(input)).resolves.toEqual({
      ok: false, code: "MANAGED_LEAD_COMMAND_FAILED",
    });
  });
});

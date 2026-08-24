import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ create: vi.fn(), attempt: vi.fn(), revalidate: vi.fn() }));
vi.mock("server-only", () => ({}));
vi.mock("next/cache", () => ({ revalidatePath: mocks.revalidate }));
vi.mock("@/lib/managed-leads", async (importOriginal) => ({
  ...await importOriginal<typeof import("@/lib/managed-leads")>(),
  executeCreateManagedLead: mocks.create,
  executeRecordManagedLeadAttempt: mocks.attempt,
}));

import { createManagedLeadAction, recordManagedLeadAttemptAction } from "./managed-lead-actions";

const key = `msp1_${"a".repeat(64)}`;
const assigneeKey = `msp1_${"b".repeat(64)}`;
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
});

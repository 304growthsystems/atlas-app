import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  create: vi.fn(), update: vi.fn(), updateDetail: vi.fn(), win: vi.fn(), revalidate: vi.fn(),
}));
vi.mock("server-only", () => ({}));
vi.mock("next/cache", () => ({ revalidatePath: mocks.revalidate }));
vi.mock("@/lib/general-sales-opportunities", async (importOriginal) => ({
  ...await importOriginal<typeof import("@/lib/general-sales-opportunities")>(),
  executeCreateGeneralSalesOpportunity: mocks.create,
  executeUpdateGeneralSalesOpportunity: mocks.update,
  executeUpdateGeneralSalesOpportunityDetail: mocks.updateDetail,
  executeWinGeneralSalesOpportunity: mocks.win,
}));

import {
  createGeneralSalesOpportunityAction,
  updateGeneralSalesOpportunityAction,
  updateGeneralSalesOpportunityDetailAction,
  winGeneralSalesOpportunityAction,
} from "./general-sales-opportunity-actions";

const operationId = "20000000-0000-4000-8000-000000000001";
const opportunityKey = `msp1_${"a".repeat(64)}`;
const ownerKey = `msp1_${"b".repeat(64)}`;
const clientKey = `msp1_${"c".repeat(64)}`;
const serviceKey = `msp1_${"d".repeat(64)}`;
const additionalServiceKey = `msp1_${"e".repeat(64)}`;
const createInput = {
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
  primaryServiceKey: serviceKey,
  additionalServiceKeys: [additionalServiceKey],
};
const updateInput = {
  opportunityKey,
  operationId,
  expectedVersion: 1,
  targetStage: "qualified",
  ownerKey,
  nextAction: "Prepare proposal",
  nextActionDueAt: "2026-08-27T14:30:00Z",
};

beforeEach(() => {
  vi.clearAllMocks();
  mocks.create.mockResolvedValue({
    opportunityKey, stage: "new", version: 1, replayed: false,
  });
  mocks.update.mockResolvedValue({
    opportunityKey, stage: "qualified", version: 2, replayed: false,
  });
  mocks.updateDetail.mockResolvedValue({
    opportunityKey, stage: "qualified", version: 2, replayed: false,
  });
  mocks.win.mockResolvedValue({
    opportunityKey, stage: "won", version: 2, replayed: false,
  });
});

describe("General Sales opportunity actions", () => {
  it("normalizes safe create text and returns the narrow result", async () => {
    await expect(createGeneralSalesOpportunityAction({
      ...createInput,
      title: "  Website \u212B growth  ",
      nextAction: "  Schedule discovery  ",
    })).resolves.toEqual({
      ok: true,
      opportunity: { opportunityKey, stage: "new", version: 1, replayed: false },
    });
    expect(mocks.create).toHaveBeenCalledWith({
      ...createInput,
      title: "Website \u00c5 growth",
      nextAction: "Schedule discovery",
    });
    expect(mocks.revalidate.mock.calls).toEqual([
      ["/sales-opportunities"], [`/sales-opportunities/${opportunityKey}`],
      ["/dashboard"], ["/managed-portfolio"], ["/pipeline"],
    ]);
  });

  it("counts normalized Unicode code points at title and next-action limits", async () => {
    const astral = "\u{1F680}";
    await expect(createGeneralSalesOpportunityAction({
      ...createInput, title: astral.repeat(160), nextAction: astral.repeat(500),
    })).resolves.toMatchObject({ ok: true });
    expect(mocks.create).toHaveBeenCalledOnce();

    vi.clearAllMocks();
    await expect(createGeneralSalesOpportunityAction({
      ...createInput, title: astral.repeat(161),
    })).resolves.toEqual({ ok: false, code: "GENERAL_SALES_OPPORTUNITY_INVALID_INPUT" });
    await expect(createGeneralSalesOpportunityAction({
      ...createInput, nextAction: astral.repeat(501),
    })).resolves.toEqual({ ok: false, code: "GENERAL_SALES_OPPORTUNITY_INVALID_INPUT" });
    expect(mocks.create).not.toHaveBeenCalled();
  });

  it.each([
    ["raw owner UUID", { ...createInput, ownerKey: operationId }],
    ["raw UUID in title", { ...createInput, title: operationId }],
    ["opaque token in action", { ...createInput, nextAction: opportunityKey }],
    ["control", { ...createInput, title: "Website\u0000growth" }],
    ["format control", { ...createInput, title: "Website\u200bgrowth" }],
    ["secret", { ...createInput, nextAction: "password=do-not-store" }],
    ["payment card", { ...createInput, nextAction: "4111 1111 1111 1111" }],
    ["invalid source", { ...createInput, sourceType: "direct_mail" }],
    ["both Client and prospect", { ...createInput, prospectName: "Prospect" }],
    ["neither Client nor prospect", { ...createInput, clientKey: null }],
    ["numeric value", { ...createInput, estimatedValueCents: 250000 }],
    ["unsafe bigint", { ...createInput, estimatedValueCents: "9223372036854775808" }],
    ["missing currency", { ...createInput, currency: null }],
    ["currency without value", {
      ...createInput, estimatedValueCents: null, currency: "USD",
    }],
    ["duplicate Service", {
      ...createInput, additionalServiceKeys: [additionalServiceKey, additionalServiceKey],
    }],
    ["primary duplicated", {
      ...createInput, additionalServiceKeys: [serviceKey],
    }],
    ["authority injection", { ...createInput, actorRole: "owner" }],
  ])("rejects %s before invoking authority", async (_label, input) => {
    await expect(createGeneralSalesOpportunityAction(input)).resolves.toEqual({
      ok: false, code: "GENERAL_SALES_OPPORTUNITY_INVALID_INPUT",
    });
    expect(mocks.create).not.toHaveBeenCalled();
  });

  it("supports a normalized prospect and an optional null financial value", async () => {
    await createGeneralSalesOpportunityAction({
      ...createInput,
      sourceType: "website",
      clientKey: null,
      prospectName: "  Atlas \u212B Prospect  ",
      estimatedValueCents: null,
      currency: null,
      primaryServiceKey: null,
      additionalServiceKeys: [],
    });
    expect(mocks.create).toHaveBeenCalledWith(expect.objectContaining({
      sourceType: "website",
      clientKey: null,
      prospectName: "Atlas \u00c5 Prospect",
      estimatedValueCents: null,
      currency: null,
    }));
  });

  it("updates active and terminal stages with exact stale evidence", async () => {
    await expect(updateGeneralSalesOpportunityAction(updateInput)).resolves.toMatchObject({
      ok: true, opportunity: { version: 2 },
    });
    expect(mocks.update).toHaveBeenCalledWith(updateInput);

    await expect(updateGeneralSalesOpportunityAction({
      ...updateInput, targetStage: "won", nextAction: null, nextActionDueAt: null,
    })).resolves.toEqual({
      ok: false, code: "GENERAL_SALES_OPPORTUNITY_INVALID_INPUT",
    });
  });

  it("validates the explicit Won Client decision and preserves replay input", async () => {
    const existing = {
      opportunityKey, operationId, expectedVersion: 1,
      resolution: "existing_client", clientKey, newClientName: null,
      createSeparateConfirmed: false,
    };
    await expect(winGeneralSalesOpportunityAction(existing)).resolves.toEqual({
      ok: true,
      opportunity: { opportunityKey, stage: "won", version: 2, replayed: false },
    });
    expect(mocks.win).toHaveBeenCalledWith(existing);

    const created = {
      ...existing, resolution: "new_client", clientKey: null,
      newClientName: "  Atlas \u212B Customer  ", createSeparateConfirmed: true,
    };
    await winGeneralSalesOpportunityAction(created);
    expect(mocks.win).toHaveBeenLastCalledWith({
      ...created, newClientName: "Atlas \u00c5 Customer",
    });

    for (const invalid of [
      { ...existing, resolution: "new_client" },
      { ...existing, newClientName: "Injected" },
      { ...existing, createSeparateConfirmed: true },
      { ...created, clientKey },
      { ...created, newClientName: operationId },
      { ...existing, actorRole: "owner" },
    ]) await expect(winGeneralSalesOpportunityAction(invalid)).resolves.toEqual({
      ok: false, code: "GENERAL_SALES_OPPORTUNITY_INVALID_INPUT",
    });
  });

  it("rejects inconsistent stage action fields and malformed versions", async () => {
    for (const input of [
      { ...updateInput, nextAction: null, nextActionDueAt: null },
      { ...updateInput, nextActionDueAt: null },
      { ...updateInput, targetStage: "lost", nextAction: "Follow up" },
      { ...updateInput, expectedVersion: 0 },
      { ...updateInput, opportunityKey: operationId },
    ]) {
      await expect(updateGeneralSalesOpportunityAction(input)).resolves.toEqual({
        ok: false, code: "GENERAL_SALES_OPPORTUNITY_INVALID_INPUT",
      });
    }
    expect(mocks.update).not.toHaveBeenCalled();
  });

  it("validates exact detail updates and preserves replay-safe input", async () => {
    const input = {
      opportunityKey, operationId, expectedVersion: 1, ownerKey,
      nextAction: "Review proposal", nextActionDueAt: "2026-08-27T14:30:00Z",
      primaryServiceKey: serviceKey,
      additionalServiceKeys: [additionalServiceKey],
      estimatedValueCents: "250000", currency: "USD",
    };
    await expect(updateGeneralSalesOpportunityDetailAction(input)).resolves.toMatchObject({
      ok: true, opportunity: { version: 2 },
    });
    expect(mocks.updateDetail).toHaveBeenCalledWith(input);

    for (const invalid of [
      { ...input, additionalServiceKeys: [serviceKey] },
      { ...input, currency: null },
      { ...input, ownerKey: operationId },
      { ...input, nextAction: "password=private" },
      { ...input, actorRole: "owner" },
    ]) await expect(updateGeneralSalesOpportunityDetailAction(invalid)).resolves.toEqual({
      ok: false, code: "GENERAL_SALES_OPPORTUNITY_INVALID_INPUT",
    });
  });

  it("rejects accessor-bearing and non-enumerable input", async () => {
    const accessor = { ...updateInput };
    Object.defineProperty(accessor, "operationId", {
      enumerable: true, get: () => operationId,
    });
    await expect(updateGeneralSalesOpportunityAction(accessor)).resolves.toEqual({
      ok: false, code: "GENERAL_SALES_OPPORTUNITY_INVALID_INPUT",
    });

    const hidden = { ...updateInput };
    Object.defineProperty(hidden, "ownerKey", { enumerable: false, value: ownerKey });
    await expect(updateGeneralSalesOpportunityAction(hidden)).resolves.toEqual({
      ok: false, code: "GENERAL_SALES_OPPORTUNITY_INVALID_INPUT",
    });
  });

  it("returns stable errors only and never revalidates a failed command", async () => {
    mocks.update.mockRejectedValueOnce(new Error(
      "GENERAL_SALES_OPPORTUNITY_STALE_VERSION private SQL",
    ));
    await expect(updateGeneralSalesOpportunityAction(updateInput)).resolves.toEqual({
      ok: false, code: "GENERAL_SALES_OPPORTUNITY_STALE_VERSION",
    });

    mocks.update.mockRejectedValueOnce(new Error(
      `operation_id=${operationId} SQLSTATE XX000 secret_constraint`,
    ));
    await expect(updateGeneralSalesOpportunityAction(updateInput)).resolves.toEqual({
      ok: false, code: "GENERAL_SALES_OPPORTUNITY_COMMAND_FAILED",
    });
    expect(mocks.revalidate).not.toHaveBeenCalled();
  });
});

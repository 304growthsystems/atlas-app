import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: vi.fn() }));

import { getCurrentContext } from "@/lib/auth";
import {
  isOperationalAttentionActionCode,
  isOperationalAttentionConditionCode,
  isOperationalAttentionKind,
  isOperationalAttentionQueueScope,
  isOperationalAttentionRow,
  isOperationalAttentionSeverity,
  loadOperationalAttention,
  OperationalAttentionQueryError,
  type OperationalAttentionRawRow,
} from "./operational-attention";

const mockedGetCurrentContext = vi.mocked(getCurrentContext);
const organizationId = "00000000-0000-4000-8000-000000000001";
const campaignId = "00000000-0000-4000-8000-000000000101";
const placementId = "00000000-0000-4000-8000-000000000201";
const attentionKey = `oa1_${"a".repeat(64)}`;

function baseRow(
  overrides: Partial<OperationalAttentionRawRow> = {},
): OperationalAttentionRawRow {
  return {
    attention_key: attentionKey,
    condition_code: "placement_confirmation_required",
    kind: "sales",
    severity: "action_required",
    queue_scope: "organization",
    subject_type: "placement",
    subject_id: placementId,
    campaign_id: campaignId,
    display_title: "Placement confirmation required",
    display_detail: "Payment requirements are satisfied and this reservation is ready for controlled confirmation.",
    due_on: null,
    due_at: null,
    days_until_due: null,
    action_code: "placement_confirm",
    can_act: true,
    ...overrides,
  };
}

function coarseFinancialRow(
  overrides: Partial<OperationalAttentionRawRow> = {},
): OperationalAttentionRawRow {
  return baseRow({
    condition_code: "financial_resolve",
    kind: "financial",
    queue_scope: "personal",
    display_title: "Payment coordination required",
    display_detail: "Payment action is required before this reservation can progress.",
    action_code: "financial_resolve",
    can_act: false,
    ...overrides,
  });
}

function rpcContext(
  data: unknown,
  role = "owner",
  error: unknown = null,
) {
  const rpc = vi.fn().mockResolvedValue({ data, error });
  mockedGetCurrentContext.mockResolvedValue({
    organizationId,
    membership: {
      id: "00000000-0000-4000-8000-000000000010",
      role,
      status: "active",
    },
    supabase: { rpc },
  } as never);
  return rpc;
}

function omit<T extends object, K extends keyof T>(value: T, key: K): Omit<T, K> {
  const { [key]: ignored, ...rest } = value;
  void ignored;
  return rest;
}

describe("operational attention taxonomy", () => {
  it.each(["critical", "action_required", "upcoming"])(
    "accepts severity %s",
    (value) => expect(isOperationalAttentionSeverity(value)).toBe(true),
  );

  it.each(["system", "sales", "artwork", "financial", "production"])(
    "accepts kind %s",
    (value) => expect(isOperationalAttentionKind(value)).toBe(true),
  );

  it.each(["personal", "organization"])(
    "accepts queue scope %s",
    (value) => expect(isOperationalAttentionQueueScope(value)).toBe(true),
  );

  it("rejects unknown taxonomy values", () => {
    expect(isOperationalAttentionSeverity("warning")).toBe(false);
    expect(isOperationalAttentionKind("task")).toBe(false);
    expect(isOperationalAttentionQueueScope("global")).toBe(false);
    expect(isOperationalAttentionActionCode("open_url")).toBe(false);
    expect(isOperationalAttentionConditionCode("task_due")).toBe(false);
  });

  it("keeps action and condition code validation closed", () => {
    expect(isOperationalAttentionActionCode("printer_submit")).toBe(true);
    expect(isOperationalAttentionActionCode("system_investigate")).toBe(true);
    expect(isOperationalAttentionConditionCode("campaign_release_required")).toBe(true);
    expect(isOperationalAttentionConditionCode("campaign_mailing_record_due_today")).toBe(true);
  });
});

describe("operational attention exact row validation", () => {
  it("accepts the exact public row shape", () => {
    expect(isOperationalAttentionRow(baseRow())).toBe(true);
    expect(Object.keys(baseRow())).toEqual([
      "attention_key",
      "condition_code",
      "kind",
      "severity",
      "queue_scope",
      "subject_type",
      "subject_id",
      "campaign_id",
      "display_title",
      "display_detail",
      "due_on",
      "due_at",
      "days_until_due",
      "action_code",
      "can_act",
    ]);
  });

  it("accepts a null-prototype data row", () => {
    expect(isOperationalAttentionRow(Object.assign(Object.create(null), baseRow())))
      .toBe(true);
  });

  it.each([
    ["extra key", { ...baseRow(), organization_id: organizationId }],
    ["missing key", omit(baseRow(), "can_act")],
    ["symbol key", Object.assign(baseRow(), { [Symbol("membership")]: "hidden" })],
    ["custom prototype", Object.assign(Object.create({ inherited: true }), baseRow())],
    ["uppercase UUID", baseRow({
      subject_id: "abcdef00-0000-4000-8000-000000000201".toUpperCase(),
    })],
    ["UUID without hyphens", baseRow({ subject_id: placementId.replaceAll("-", "") })],
    ["bad attention version", baseRow({ attention_key: `oa2_${"a".repeat(64)}` })],
    ["raw identity key", baseRow({ attention_key: `oa1_${organizationId}` })],
    ["unknown condition", baseRow({ condition_code: "unknown" as never })],
    ["unknown action", baseRow({ action_code: "url" as never })],
    ["wrong kind", baseRow({ kind: "financial" })],
    ["wrong action for condition", baseRow({ action_code: "financial_resolve" })],
    ["wrong subject type", baseRow({ subject_type: "campaign" })],
    ["campaign subject mismatch", baseRow({ subject_type: "campaign", subject_id: placementId })],
    ["placement without campaign", baseRow({ campaign_id: null })],
    ["unbounded title", baseRow({ display_title: "x".repeat(161) })],
    ["unbounded detail", baseRow({ display_detail: "x".repeat(501) })],
    ["untrimmed text", baseRow({ display_title: " needs trim " })],
    ["embedded UUID", baseRow({ display_detail: `Evidence ${placementId}` })],
    ["database URL", baseRow({ display_detail: "Open https://unsafe.example" })],
    ["internal identifier", baseRow({ display_detail: "membership_id leaked" })],
    ["unexpected deadline", baseRow({ due_on: "2026-08-08", days_until_due: 0 })],
    ["upcoming F1 row", baseRow({ severity: "upcoming" })],
  ])("rejects malformed or overbroad rows: %s", (_label, row) => {
    expect(isOperationalAttentionRow(row)).toBe(false);
  });

  it("rejects accessor-backed fields", () => {
    const row = baseRow();
    Object.defineProperty(row, "display_title", {
      enumerable: true,
      get: () => "Placement confirmation required",
    });
    expect(isOperationalAttentionRow(row)).toBe(false);
  });

  it.each([
    ["date overdue", baseRow({
      condition_code: "sales_inventory_overdue",
      subject_type: "campaign",
      subject_id: campaignId,
      kind: "sales",
      campaign_id: campaignId,
      due_on: "2026-08-07",
      days_until_due: -1,
      action_code: "campaign_fill_inventory",
    })],
    ["date today", baseRow({
      condition_code: "sales_inventory_due_today",
      subject_type: "campaign",
      subject_id: campaignId,
      kind: "sales",
      campaign_id: campaignId,
      due_on: "2026-08-08",
      days_until_due: 0,
      action_code: "campaign_fill_inventory",
    })],
    ["timestamp overdue", baseRow({
      condition_code: "artwork_submission_overdue",
      kind: "artwork",
      due_at: "2026-08-08T12:00:00-04:00",
      days_until_due: 0,
      action_code: "artwork_version_record",
    })],
    ["timestamp today", baseRow({
      condition_code: "artwork_revision_due_today",
      kind: "artwork",
      due_at: "2026-08-08T23:00:00Z",
      days_until_due: 0,
      action_code: "artwork_version_record",
    })],
  ])("accepts canonical %s deadline semantics", (_label, row) => {
    expect(isOperationalAttentionRow(row)).toBe(true);
  });

  it.each([
    ["impossible date", "2026-02-30"],
    ["noncanonical date", "08/08/2026"],
    ["timestamp without offset", "2026-08-08T12:00:00"],
    ["timestamp with space", "2026-08-08 12:00:00Z"],
  ])("rejects %s", (label, value) => {
    const timestamp = label.startsWith("timestamp");
    expect(isOperationalAttentionRow(baseRow({
      condition_code: timestamp
        ? "artwork_submission_overdue"
        : "sales_inventory_overdue",
      kind: timestamp ? "artwork" : "sales",
      subject_type: timestamp ? "placement" : "campaign",
      subject_id: timestamp ? placementId : campaignId,
      campaign_id: campaignId,
      due_on: timestamp ? null : value,
      due_at: timestamp ? value : null,
      days_until_due: timestamp ? 0 : -1,
      action_code: timestamp ? "artwork_version_record" : "campaign_fill_inventory",
    }))).toBe(false);
  });
});

describe("operational attention loader", () => {
  beforeEach(() => mockedGetCurrentContext.mockReset());

  it("uses one RPC call and the trusted selected organization", async () => {
    const rpc = rpcContext([baseRow()]);
    const result = await loadOperationalAttention();

    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith("get_operational_attention", {
      p_org_id: organizationId,
      p_limit: 100,
    });
    expect(result).toEqual([{
      attentionKey,
      conditionCode: "placement_confirmation_required",
      kind: "sales",
      severity: "action_required",
      queueScope: "organization",
      subject: { type: "placement", id: placementId, campaignId },
      display: {
        title: "Placement confirmation required",
        detail: "Payment requirements are satisfied and this reservation is ready for controlled confirmation.",
      },
      deadline: { dueOn: null, dueAt: null, daysUntilDue: null },
      actionCode: "placement_confirm",
      canAct: true,
    }]);
    expect(JSON.stringify(result)).not.toMatch(/organizationId|membership|actor|opportunity/);
  });

  it("passes a validated custom limit and enforces the returned maximum", async () => {
    const rpc = rpcContext([baseRow()]);
    await loadOperationalAttention(1);
    expect(rpc).toHaveBeenCalledWith("get_operational_attention", {
      p_org_id: organizationId,
      p_limit: 1,
    });

    rpcContext([baseRow(), baseRow({ attention_key: `oa1_${"b".repeat(64)}` })]);
    await expect(loadOperationalAttention(1)).rejects.toBeInstanceOf(
      OperationalAttentionQueryError,
    );
  });

  it.each([0, 201, 1.5, Number.NaN])(
    "rejects invalid limit %s before context or RPC",
    async (limit) => {
      await expect(loadOperationalAttention(limit)).rejects.toBeInstanceOf(
        OperationalAttentionQueryError,
      );
      expect(mockedGetCurrentContext).not.toHaveBeenCalled();
    },
  );

  it("rejects more than 200 rows even if the RPC result is malformed that way", async () => {
    rpcContext(Array.from({ length: 201 }, (_, index) => baseRow({
      attention_key: `oa1_${index.toString(16).padStart(64, "0")}`,
    })));
    await expect(loadOperationalAttention(200)).rejects.toBeInstanceOf(
      OperationalAttentionQueryError,
    );
  });

  it.each([null, {}, { rows: [] }, "not-an-array"])(
    "rejects malformed RPC data %#",
    async (data) => {
      rpcContext(data);
      await expect(loadOperationalAttention()).rejects.toBeInstanceOf(
        OperationalAttentionQueryError,
      );
    },
  );

  it("redacts raw RPC errors", async () => {
    rpcContext(null, "owner", {
      code: "XX999",
      message: "SQLSTATE secret receipt_id 00000000-0000-4000-8000-000000000999",
      details: "internal query",
    });
    const error = await loadOperationalAttention().catch((caught) => caught);
    expect(error).toBeInstanceOf(OperationalAttentionQueryError);
    expect(String(error)).toBe("OperationalAttentionQueryError: Operational attention could not be loaded.");
    expect(JSON.stringify(error)).not.toContain("XX999");
  });

  it("rejects duplicate attention identities", async () => {
    rpcContext([baseRow(), baseRow()]);
    await expect(loadOperationalAttention()).rejects.toBeInstanceOf(
      OperationalAttentionQueryError,
    );
  });

  it("rejects a priority inversion", async () => {
    rpcContext([
      baseRow(),
      baseRow({
        attention_key: `oa1_${"b".repeat(64)}`,
        condition_code: "financial_evidence_conflict",
        kind: "financial",
        severity: "critical",
        action_code: "financial_resolve",
        can_act: false,
      }),
    ]);
    await expect(loadOperationalAttention()).rejects.toBeInstanceOf(
      OperationalAttentionQueryError,
    );
  });

  it("normalizes explicit-offset timestamps in the view model", async () => {
    rpcContext([baseRow({
      condition_code: "artwork_submission_overdue",
      kind: "artwork",
      due_at: "2026-08-08T12:00:00-04:00",
      days_until_due: 0,
      action_code: "artwork_version_record",
    })]);
    const [row] = await loadOperationalAttention();
    expect(row.deadline.dueAt).toBe("2026-08-08T16:00:00.000Z");
  });

  it("allows only the single coarse financial condition for a salesperson", async () => {
    const rpc = rpcContext([coarseFinancialRow()], "salesperson");
    const rows = await loadOperationalAttention();
    expect(rows).toHaveLength(1);
    expect(rows[0].conditionCode).toBe("financial_resolve");
    expect(rows[0].canAct).toBe(false);
    expect(rpc).toHaveBeenCalledTimes(1);
  });

  it("rejects exact financial disclosure to a salesperson", async () => {
    rpcContext([baseRow({
      condition_code: "financial_payment_unsatisfied",
      kind: "financial",
      queue_scope: "personal",
      action_code: "financial_resolve",
      can_act: false,
    })], "salesperson");
    await expect(loadOperationalAttention()).rejects.toBeInstanceOf(
      OperationalAttentionQueryError,
    );
  });

  it.each(["sales_manager", "designer"])(
    "allows only the fixed campaign-level financial blocker for %s",
    async (role) => {
      rpcContext([baseRow({
        condition_code: "campaign_production_blocked",
        kind: "production",
        subject_type: "campaign",
        subject_id: campaignId,
        campaign_id: campaignId,
        display_title: "Campaign production is blocked",
        display_detail: "Financial requirements are blocking production.",
        action_code: "campaign_production_review",
        can_act: false,
      })], role);
      await expect(loadOperationalAttention()).resolves.toHaveLength(1);
    },
  );

  it("rejects precise financial rows for Sales Manager", async () => {
    rpcContext([baseRow({
      condition_code: "financial_requirement_missing",
      kind: "financial",
      action_code: "financial_requirement_create",
    })], "sales_manager");
    await expect(loadOperationalAttention()).rejects.toBeInstanceOf(
      OperationalAttentionQueryError,
    );
  });

  it("rejects irrelevant non-financial rows for Finance", async () => {
    rpcContext([baseRow()], "finance");
    await expect(loadOperationalAttention()).rejects.toBeInstanceOf(
      OperationalAttentionQueryError,
    );
  });

  it("denies Advertiser before calling the RPC", async () => {
    const rpc = rpcContext([], "advertiser");
    await expect(loadOperationalAttention()).rejects.toBeInstanceOf(
      OperationalAttentionQueryError,
    );
    expect(rpc).not.toHaveBeenCalled();
  });

  it("fails closed when trusted membership context is absent", async () => {
    const rpc = vi.fn();
    mockedGetCurrentContext.mockResolvedValue({
      organizationId,
      supabase: { rpc },
    } as never);
    await expect(loadOperationalAttention()).rejects.toBeInstanceOf(
      OperationalAttentionQueryError,
    );
    expect(rpc).not.toHaveBeenCalled();
  });
});

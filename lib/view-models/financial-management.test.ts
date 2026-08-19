import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));
vi.mock("next/navigation", () => ({
  redirect: vi.fn((url: string) => {
    throw new Error(`REDIRECT:${url}`);
  }),
}));
vi.mock("@/lib/auth", () => ({
  getCurrentContext: vi.fn(),
}));

import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError } from "@/lib/query";
import {
  buildAllocationViewModel,
  buildFinancialManagementPageData,
  buildPlacementFinancialStatusViewModel,
  buildReceiptViewModel,
  formatMoneyDisplay,
  formatUtcDateTimeDisplay,
  isPaymentAdvertiserOptionRow,
  isPaymentAllocationSummaryRow,
  isPaymentReceiptSummaryRow,
  isPlacementFinancialStatusRow,
  loadFinancialManagementPageData,
  loadPaymentNavigationFocus,
  type PaymentAdvertiserOptionRow,
  type PaymentAllocationSummaryRow,
  type PaymentReceiptSummaryRow,
  type PlacementFinancialStatusRow,
} from "./financial-management";

const mockedGetCurrentContext = vi.mocked(getCurrentContext);

const organizationId = "00000000-0000-4000-8000-000000000001";
type RpcResponse = { data: unknown; error: unknown };

function createSupabaseStub(responses: Record<string, RpcResponse>) {
  const rpcCalls: Array<{ name: string; args: Record<string, unknown> }> = [];
  const fromCalls: string[] = [];
  const supabase = {
    from: vi.fn((table: string) => {
      fromCalls.push(table);
      throw new Error("Direct table access is forbidden in the financial loader.");
    }),
    rpc: vi.fn((name: string, args: Record<string, unknown>) => {
      rpcCalls.push({ name, args });
      return Promise.resolve(responses[name] ?? { data: null, error: null });
    }),
  };

  return { supabase, rpcCalls, fromCalls };
}

function basePlacementRow(overrides: Partial<PlacementFinancialStatusRow> = {}): PlacementFinancialStatusRow {
  return {
    placement_id: "00000000-0000-4000-8000-000000000101",
    advertiser_id: "00000000-0000-4000-8000-000000000201",
    advertiser_name: "Atlas Dental",
    campaign_id: "00000000-0000-4000-8000-000000000301",
    campaign_name: "Spring Campaign",
    campaign_status: "selling",
    campaign_slot_id: "00000000-0000-4000-8000-000000000401",
    slot_identifier: "A-01",
    placement_status: "reserved",
    sale_price_cents: "10000",
    currency: "USD",
    payment_requirement_id: "00000000-0000-4000-8000-000000000501",
    requirement_present: true,
    required_amount_cents: "10000",
    gross_allocated_amount_cents: "10000",
    cleared_allocated_amount_cents: "10000",
    reversed_amount_cents: "0",
    net_cleared_allocated_amount_cents: "10000",
    full_waiver_present: false,
    requirement_satisfied: true,
    evidence_conflict_detected: false,
    ...overrides,
  };
}

function baseReceiptRow(overrides: Partial<PaymentReceiptSummaryRow> = {}): PaymentReceiptSummaryRow {
  return {
    receipt_id: "00000000-0000-4000-8000-000000000601",
    advertiser_id: "00000000-0000-4000-8000-000000000201",
    advertiser_name: "Atlas Dental",
    gross_amount_cents: "10000",
    currency: "USD",
    payment_method: "ach",
    received_at: "2026-01-01T10:00:00Z",
    cleared: true,
    cleared_at: "2026-01-01T10:30:00Z",
    total_allocated_amount_cents: "10000",
    remaining_allocatable_amount_cents: "0",
    allocation_count: "1",
    ...overrides,
  };
}

function baseAllocationRow(overrides: Partial<PaymentAllocationSummaryRow> = {}): PaymentAllocationSummaryRow {
  return {
    payment_allocation_id: "00000000-0000-4000-8000-000000000701",
    receipt_id: "00000000-0000-4000-8000-000000000601",
    placement_id: "00000000-0000-4000-8000-000000000101",
    payment_requirement_id: "00000000-0000-4000-8000-000000000501",
    advertiser_id: "00000000-0000-4000-8000-000000000201",
    advertiser_name: "Atlas Dental",
    campaign_id: "00000000-0000-4000-8000-000000000301",
    campaign_name: "Spring Campaign",
    campaign_slot_id: "00000000-0000-4000-8000-000000000401",
    slot_identifier: "A-01",
    allocated_amount_cents: "10000",
    currency: "USD",
    receipt_cleared: true,
    cleared_at: "2026-01-01T10:30:00Z",
    reversed_amount_cents: "0",
    remaining_reversible_amount_cents: "10000",
    reversal_count: "0",
    allocation_created_at: "2026-01-01T10:15:00Z",
    ...overrides,
  };
}

function baseAdvertiserOptionRow(overrides: Partial<PaymentAdvertiserOptionRow> = {}): PaymentAdvertiserOptionRow {
  return {
    advertiser_id: "00000000-0000-4000-8000-000000000201",
    advertiser_name: "Atlas Dental",
    ...overrides,
  };
}

function nullProto<T extends object>(value: T): T {
  return Object.assign(Object.create(null), value);
}

function withAccessor<T extends object>(value: T, key: string, getterValue: unknown): T {
  const copy = { ...value };
  Object.defineProperty(copy, key, {
    enumerable: true,
    configurable: true,
    get: () => getterValue,
  });
  return copy;
}

function withInheritedKey<T extends object>(value: T): T {
  const prototype = { inherited: true };
  Object.defineProperty(prototype, "inherited", { enumerable: true, value: true });
  return Object.assign(Object.create(prototype), value);
}

function omitKey<T extends object, K extends keyof T>(value: T, key: K): Omit<T, K> {
  const { [key]: omitted, ...rest } = value as T & Record<PropertyKey, unknown>;
  void omitted;
  return rest as Omit<T, K>;
}

describe("financial management row validation", () => {
  it.each([
    ["plain object", basePlacementRow()],
    ["null prototype object", nullProto(basePlacementRow())],
  ])("accepts a valid placement row as a %s", (_label, row) => {
    expect(isPlacementFinancialStatusRow(row)).toBe(true);
  });

  it.each([
    ["extra key", { ...basePlacementRow(), secret: true }],
    ["missing key", omitKey(basePlacementRow(), "evidence_conflict_detected")],
    ["accessor", withAccessor(basePlacementRow(), "advertiser_name", "Atlas Dental")],
    ["inherited enumerable key", withInheritedKey(basePlacementRow())],
    ["symbol key", (() => { const row = basePlacementRow(); return Object.assign(row, { [Symbol("secret")]: 1 }); })()],
    ["invalid uuid", basePlacementRow({ placement_id: "NOT-A-UUID" })],
    ["invalid enum", basePlacementRow({ campaign_status: "posted" as never })],
    ["invalid currency", basePlacementRow({ currency: "usd" })],
    ["invalid boolean", basePlacementRow({ requirement_present: "true" as never })],
    ["invalid nullable field", basePlacementRow({ requirement_present: false, payment_requirement_id: "00000000-0000-4000-8000-000000000999" })],
    ["unsafe bigint", basePlacementRow({ sale_price_cents: "9223372036854775808" })],
    ["noncanonical bigint", basePlacementRow({ sale_price_cents: "+1" })],
  ])("rejects malformed placement rows: %s", (_label, row) => {
    expect(isPlacementFinancialStatusRow(row)).toBe(false);
  });

  it.each([
    ["plain object", baseReceiptRow()],
    ["null prototype object", nullProto(baseReceiptRow())],
  ])("accepts a valid receipt row as a %s", (_label, row) => {
    expect(isPaymentReceiptSummaryRow(row)).toBe(true);
  });

  it.each([
    ["extra key", { ...baseReceiptRow(), secret: true }],
    ["missing key", omitKey(baseReceiptRow(), "allocation_count")],
    ["accessor", withAccessor(baseReceiptRow(), "advertiser_name", "Atlas Dental")],
    ["inherited enumerable key", withInheritedKey(baseReceiptRow())],
    ["symbol key", (() => { const row = baseReceiptRow(); return Object.assign(row, { [Symbol("secret")]: 1 }); })()],
    ["invalid uuid", baseReceiptRow({ receipt_id: "bad" })],
    ["invalid enum", baseReceiptRow({ payment_method: "wire" as never })],
    ["invalid currency", baseReceiptRow({ currency: "usd" })],
    ["invalid timestamp", baseReceiptRow({ received_at: "2026-01-01" })],
    ["invalid boolean", baseReceiptRow({ cleared: "true" as never })],
    ["invalid nullable field", baseReceiptRow({ cleared: true, cleared_at: null })],
    ["unsafe bigint", baseReceiptRow({ gross_amount_cents: "9223372036854775808" })],
    ["noncanonical bigint", baseReceiptRow({ total_allocated_amount_cents: "01" })],
  ])("rejects malformed receipt rows: %s", (_label, row) => {
    expect(isPaymentReceiptSummaryRow(row)).toBe(false);
  });

  it.each([
    ["plain object", baseAllocationRow()],
    ["null prototype object", nullProto(baseAllocationRow())],
  ])("accepts a valid allocation row as a %s", (_label, row) => {
    expect(isPaymentAllocationSummaryRow(row)).toBe(true);
  });

  it.each([
    ["extra key", { ...baseAllocationRow(), secret: true }],
    ["missing key", omitKey(baseAllocationRow(), "reversal_count")],
    ["accessor", withAccessor(baseAllocationRow(), "campaign_name", "Spring Campaign")],
    ["inherited enumerable key", withInheritedKey(baseAllocationRow())],
    ["symbol key", (() => { const row = baseAllocationRow(); return Object.assign(row, { [Symbol("secret")]: 1 }); })()],
    ["invalid uuid", baseAllocationRow({ payment_allocation_id: "bad" })],
    ["invalid currency", baseAllocationRow({ currency: "usd" })],
    ["invalid boolean", baseAllocationRow({ receipt_cleared: "true" as never })],
    ["invalid timestamp", baseAllocationRow({ allocation_created_at: "2026-01-01" })],
    ["invalid nullable field", baseAllocationRow({ receipt_cleared: false, cleared_at: "2026-01-01T10:30:00Z" })],
    ["unsafe bigint", baseAllocationRow({ allocated_amount_cents: "9223372036854775808" })],
    ["noncanonical bigint", baseAllocationRow({ reversed_amount_cents: "1.0" })],
  ])("rejects malformed allocation rows: %s", (_label, row) => {
    expect(isPaymentAllocationSummaryRow(row)).toBe(false);
  });

  it.each([
    ["plain object", baseAdvertiserOptionRow()],
    ["null prototype object", nullProto(baseAdvertiserOptionRow())],
  ])("accepts a valid advertiser option row as a %s", (_label, row) => {
    expect(isPaymentAdvertiserOptionRow(row)).toBe(true);
  });

  it.each([
    ["extra key", { ...baseAdvertiserOptionRow(), secret: true }],
    ["missing key", omitKey(baseAdvertiserOptionRow(), "advertiser_name")],
    ["accessor", withAccessor(baseAdvertiserOptionRow(), "advertiser_name", "Atlas Dental")],
    ["inherited enumerable key", withInheritedKey(baseAdvertiserOptionRow())],
    ["symbol key", (() => { const row = baseAdvertiserOptionRow(); return Object.assign(row, { [Symbol("secret")]: 1 }); })()],
    ["invalid uuid", baseAdvertiserOptionRow({ advertiser_id: "bad" })],
    ["invalid text", baseAdvertiserOptionRow({ advertiser_name: "" })],
  ])("rejects malformed advertiser option rows: %s", (_label, row) => {
    expect(isPaymentAdvertiserOptionRow(row)).toBe(false);
  });
});

describe("financial management formatting", () => {
  it("formats exact cents without floating-point conversion", () => {
    expect(formatMoneyDisplay("0", "USD")).toBe("USD 0.00");
    expect(formatMoneyDisplay("1", "USD")).toBe("USD 0.01");
    expect(formatMoneyDisplay("100", "USD")).toBe("USD 1.00");
    expect(formatMoneyDisplay("123456", "EUR")).toBe("EUR 1,234.56");
    expect(formatMoneyDisplay("9223372036854775807", "USD")).toBe("USD 92,233,720,368,547,758.07");
  });

  it("formats deterministic UTC timestamps", () => {
    expect(formatUtcDateTimeDisplay("2026-01-01T10:00:00Z")).toBe("Jan 1, 2026, 10:00 AM");
    expect(formatUtcDateTimeDisplay(null)).toBeNull();
  });
});

describe("financial management view models", () => {
  it("derives the exact placement management state precedence", () => {
    const page = buildFinancialManagementPageData({
      placements: [
        basePlacementRow({ requirement_present: true, evidence_conflict_detected: true, requirement_satisfied: false, full_waiver_present: false }),
        basePlacementRow({ placement_id: "00000000-0000-4000-8000-000000000102", requirement_present: false, payment_requirement_id: null, required_amount_cents: null, gross_allocated_amount_cents: "0", cleared_allocated_amount_cents: "0", reversed_amount_cents: "0", net_cleared_allocated_amount_cents: "0", requirement_satisfied: false }),
        basePlacementRow({ placement_id: "00000000-0000-4000-8000-000000000103", full_waiver_present: true, requirement_satisfied: true, gross_allocated_amount_cents: "0", cleared_allocated_amount_cents: "0", reversed_amount_cents: "0", net_cleared_allocated_amount_cents: "0" }),
        basePlacementRow({ placement_id: "00000000-0000-4000-8000-000000000104", requirement_satisfied: true }),
        basePlacementRow({ placement_id: "00000000-0000-4000-8000-000000000105", requirement_satisfied: false, gross_allocated_amount_cents: "5000", cleared_allocated_amount_cents: "2000", reversed_amount_cents: "0", net_cleared_allocated_amount_cents: "2000" }),
        basePlacementRow({ placement_id: "00000000-0000-4000-8000-000000000106", requirement_satisfied: false, gross_allocated_amount_cents: "5000", cleared_allocated_amount_cents: "0", reversed_amount_cents: "0", net_cleared_allocated_amount_cents: "0" }),
        basePlacementRow({ placement_id: "00000000-0000-4000-8000-000000000107", requirement_satisfied: false, gross_allocated_amount_cents: "0", cleared_allocated_amount_cents: "0", reversed_amount_cents: "0", net_cleared_allocated_amount_cents: "0" }),
      ],
      receipts: [
        baseReceiptRow({ receipt_id: "00000000-0000-4000-8000-000000000801", cleared: false, cleared_at: null, total_allocated_amount_cents: "0", remaining_allocatable_amount_cents: "10000", allocation_count: "0" }),
        baseReceiptRow({ receipt_id: "00000000-0000-4000-8000-000000000802", total_allocated_amount_cents: "10000", remaining_allocatable_amount_cents: "0", allocation_count: "1" }),
      ],
      allocations: [
        baseAllocationRow({ payment_allocation_id: "00000000-0000-4000-8000-000000000901", reversed_amount_cents: "0", remaining_reversible_amount_cents: "10000", reversal_count: "0" }),
        baseAllocationRow({ payment_allocation_id: "00000000-0000-4000-8000-000000000902", reversed_amount_cents: "4000", remaining_reversible_amount_cents: "6000", reversal_count: "1" }),
        baseAllocationRow({ payment_allocation_id: "00000000-0000-4000-8000-000000000903", reversed_amount_cents: "10000", remaining_reversible_amount_cents: "0", reversal_count: "2" }),
      ],
      advertiserOptions: [baseAdvertiserOptionRow()],
    });

    expect(page.placements.map((row) => row.managementState)).toEqual([
      "evidence_conflict",
      "requirement_missing",
      "waived",
      "satisfied",
      "partially_satisfied",
      "allocated_uncleared",
      "unpaid",
    ]);
    expect(page.receipts.map((row) => row.allocationState)).toEqual([
      "unallocated",
      "fully_allocated",
    ]);
    expect(page.allocations.map((row) => row.reversalState)).toEqual([
      "none",
      "partially_reversed",
      "fully_reversed",
    ]);
    expect(page.summary).toEqual({
      placementCount: 7,
      requirementMissingCount: 1,
      satisfiedCount: 2,
      waiverCount: 1,
      evidenceConflictCount: 1,
      receiptCount: 2,
      unclearedReceiptCount: 1,
      allocatableReceiptCount: 1,
      allocationCount: 3,
      reversibleAllocationCount: 2,
    });
    expect(Object.keys(page.summary)).not.toContain("monetaryTotal");
  });

  it("excludes sensitive fields from the page model", () => {
    const page = buildFinancialManagementPageData({
      placements: [basePlacementRow()],
      receipts: [baseReceiptRow()],
      allocations: [baseAllocationRow()],
      advertiserOptions: [baseAdvertiserOptionRow()],
    });

    const serialized = JSON.stringify(page);
    for (const forbidden of [
      "operation",
      "user_id",
      "membership",
      "clearance",
      "reversal_reason",
      "reason",
      "storage",
      "audit",
    ]) {
      expect(serialized).not.toContain(forbidden);
    }
  });

  it("builds safe display records from validated rows", () => {
    expect(buildPlacementFinancialStatusViewModel(basePlacementRow()).managementState).toBe("satisfied");
    expect(buildReceiptViewModel(baseReceiptRow()).allocationState).toBe("fully_allocated");
    expect(buildAllocationViewModel(baseAllocationRow()).reversalState).toBe("none");
  });
});

describe("financial management loader", () => {
  beforeEach(() => {
    mockedGetCurrentContext.mockReset();
  });

  it("passes the trusted organization id to all read RPCs and never queries tables directly", async () => {
    const { supabase, rpcCalls, fromCalls } = createSupabaseStub({
      list_placement_financial_statuses: { data: [basePlacementRow()], error: null },
      list_payment_receipt_summaries: { data: [baseReceiptRow()], error: null },
      list_payment_allocation_summaries: { data: [baseAllocationRow()], error: null },
      list_payment_advertiser_options: { data: [baseAdvertiserOptionRow()], error: null },
    });

    mockedGetCurrentContext.mockResolvedValue({
      supabase,
      organizationId,
      membership: { id: "00000000-0000-4000-8000-000000000010", role: "finance", status: "active" },
    } as never);

    const page = await loadFinancialManagementPageData();

    expect(fromCalls).toEqual([]);
    expect(rpcCalls.map((call) => call.name)).toEqual([
      "list_placement_financial_statuses",
      "list_payment_receipt_summaries",
      "list_payment_allocation_summaries",
      "list_payment_advertiser_options",
    ]);
    for (const call of rpcCalls) {
      expect(call.args).toEqual({ p_org_id: organizationId });
    }
    expect(page.summary.placementCount).toBe(1);
    expect(page.canWaivePaymentRequirements).toBe(false);
  });

  it("normalizes safe PostgREST bigint numbers before strict validation", async () => {
    const placement = basePlacementRow();
    const { supabase } = createSupabaseStub({
      list_placement_financial_statuses: {
        data: [{
          ...placement,
          sale_price_cents: 10000,
          gross_allocated_amount_cents: 0,
          cleared_allocated_amount_cents: 0,
          reversed_amount_cents: 0,
          net_cleared_allocated_amount_cents: 0,
        }],
        error: null,
      },
      list_payment_receipt_summaries: { data: [], error: null },
      list_payment_allocation_summaries: { data: [], error: null },
      list_payment_advertiser_options: { data: [baseAdvertiserOptionRow()], error: null },
    });
    mockedGetCurrentContext.mockResolvedValue({
      supabase,
      organizationId,
      membership: { id: "00000000-0000-4000-8000-000000000010", role: "owner", status: "active" },
    } as never);

    const page = await loadFinancialManagementPageData();

    expect(page.placements[0]?.salePrice.cents).toBe("10000");
    expect(page.placements[0]?.totals.netClearedCents).toBe("0");
  });

  it.each([
    ["owner", true],
    ["administrator", true],
    ["finance", false],
  ] as const)("derives the waiver capability from trusted %s membership context", async (role, expected) => {
    const { supabase } = createSupabaseStub({
      list_placement_financial_statuses: { data: [basePlacementRow()], error: null },
      list_payment_receipt_summaries: { data: [baseReceiptRow()], error: null },
      list_payment_allocation_summaries: { data: [baseAllocationRow()], error: null },
      list_payment_advertiser_options: { data: [baseAdvertiserOptionRow()], error: null },
    });

    mockedGetCurrentContext.mockResolvedValue({
      supabase,
      organizationId,
      membership: { id: "00000000-0000-4000-8000-000000000010", role, status: "active" },
    } as never);

    const page = await loadFinancialManagementPageData();

    expect(page.canWaivePaymentRequirements).toBe(expected);
    expect(JSON.stringify(page)).not.toContain('"role"');
    expect(loadFinancialManagementPageData.length).toBe(0);
  });

  it("redirects denied roles before any read RPC runs", async () => {
    const { supabase, rpcCalls } = createSupabaseStub({});

    mockedGetCurrentContext.mockResolvedValue({
      supabase,
      organizationId,
      membership: { id: "00000000-0000-4000-8000-000000000010", role: "sales_manager", status: "active" },
    } as never);

    await expect(loadFinancialManagementPageData()).rejects.toThrow("REDIRECT:/payments?error=unauthorized");
    expect(rpcCalls).toEqual([]);
  });

  it("fails closed when trusted membership context is missing", async () => {
    const { supabase, rpcCalls } = createSupabaseStub({});

    mockedGetCurrentContext.mockResolvedValue({
      supabase,
      organizationId,
    } as never);

    await expect(loadFinancialManagementPageData()).rejects.toBeInstanceOf(TypeError);
    expect(rpcCalls).toEqual([]);
  });

  it("fails closed when one RPC result is malformed", async () => {
    const { supabase, rpcCalls } = createSupabaseStub({
      list_placement_financial_statuses: { data: [basePlacementRow()], error: null },
      list_payment_receipt_summaries: { data: [baseReceiptRow({ allocation_count: "-1" as never })], error: null },
      list_payment_allocation_summaries: { data: [baseAllocationRow()], error: null },
      list_payment_advertiser_options: { data: [baseAdvertiserOptionRow()], error: null },
    });

    mockedGetCurrentContext.mockResolvedValue({
      supabase,
      organizationId,
      membership: { id: "00000000-0000-4000-8000-000000000010", role: "owner", status: "active" },
    } as never);

    await expect(loadFinancialManagementPageData()).rejects.toBeInstanceOf(ApplicationQueryError);
    expect(rpcCalls.map((call) => call.name)).toEqual([
      "list_placement_financial_statuses",
      "list_payment_receipt_summaries",
    ]);
  });

  it("fails closed when an RPC returns a raw error", async () => {
    const { supabase, rpcCalls } = createSupabaseStub({
      list_placement_financial_statuses: { data: null, error: { code: "PGRST", message: "failed" } },
    });

    mockedGetCurrentContext.mockResolvedValue({
      supabase,
      organizationId,
      membership: { id: "00000000-0000-4000-8000-000000000010", role: "owner", status: "active" },
    } as never);

    await expect(loadFinancialManagementPageData()).rejects.toBeInstanceOf(ApplicationQueryError);
    expect(rpcCalls).toEqual([
      { name: "list_placement_financial_statuses", args: { p_org_id: organizationId } },
    ]);
  });

  it("strictly resolves a bounded payment focus through trusted context", async () => {
    const receiptOne = "00000000-0000-4000-8000-000000000601";
    const receiptTwo = "00000000-0000-4000-8000-000000000602";
    const { supabase, rpcCalls, fromCalls } = createSupabaseStub({
      resolve_command_center_payment_navigation: {
        data: [
          {
            action_code: "financial_receipt_allocate",
            placement_id: "00000000-0000-4000-8000-000000000101",
            receipt_id: receiptOne,
          },
          {
            action_code: "financial_receipt_allocate",
            placement_id: "00000000-0000-4000-8000-000000000101",
            receipt_id: receiptTwo,
          },
        ],
        error: null,
      },
    });
    mockedGetCurrentContext.mockResolvedValue({
      supabase,
      organizationId,
      membership: { id: "00000000-0000-4000-8000-000000000010", role: "finance", status: "active" },
    } as never);

    const key = `ccn1_${"d".repeat(64)}`;
    await expect(loadPaymentNavigationFocus(key)).resolves.toEqual({
      actionCode: "financial_receipt_allocate",
      placementId: "00000000-0000-4000-8000-000000000101",
      receiptIds: [receiptOne, receiptTwo],
    });
    expect(rpcCalls).toEqual([{
      name: "resolve_command_center_payment_navigation",
      args: { p_org_id: organizationId, p_navigation_key: key },
    }]);
    expect(fromCalls).toEqual([]);
  });

  it("rejects malformed payment focus DTOs and does not call the resolver for tampered keys", async () => {
    const { supabase, rpcCalls } = createSupabaseStub({
      resolve_command_center_payment_navigation: {
        data: [{
          action_code: "financial_receipt_clear",
          placement_id: "00000000-0000-4000-8000-000000000101",
          receipt_id: null,
        }],
        error: null,
      },
    });
    mockedGetCurrentContext.mockResolvedValue({
      supabase,
      organizationId,
      membership: { id: "00000000-0000-4000-8000-000000000010", role: "owner", status: "active" },
    } as never);

    await expect(loadPaymentNavigationFocus(`ccn1_${"d".repeat(64)}`))
      .rejects.toBeInstanceOf(ApplicationQueryError);
    await expect(loadPaymentNavigationFocus("tampered")).resolves.toBeNull();
    expect(rpcCalls).toHaveLength(1);
  });
});

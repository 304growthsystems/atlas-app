import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi, beforeEach } from "vitest";

import type {
  AllocationViewModel,
  FinancialManagementPageData,
  PlacementFinancialStatusViewModel,
  ReceiptViewModel,
} from "@/lib/view-models/financial-management";

const mocks = vi.hoisted(() => ({
  loadFinancialManagementPageData: vi.fn(),
  createClient: vi.fn(),
}));

vi.mock("@/lib/view-models/financial-management", () => ({
  loadFinancialManagementPageData: mocks.loadFinancialManagementPageData,
}));

vi.mock("@/lib/supabase/server", () => ({
  createClient: mocks.createClient,
}));

import PaymentsPage from "./page";

function placement(overrides: Partial<PlacementFinancialStatusViewModel> = {}): PlacementFinancialStatusViewModel {
  return {
    placementId: "00000000-0000-4000-8000-000000000101",
    advertiserId: "00000000-0000-4000-8000-000000000201",
    advertiserName: "Atlas Dental",
    campaignId: "00000000-0000-4000-8000-000000000301",
    campaignName: "Spring Campaign",
    campaignStatus: "selling",
    campaignSlotId: "00000000-0000-4000-8000-000000000401",
    slotIdentifier: "A-01",
    placementStatus: "reserved",
    salePrice: {
      cents: "10000",
      currency: "USD",
      formatted: "USD 100.00",
    },
    requirement: {
      present: true,
      paymentRequirementId: "00000000-0000-4000-8000-000000000501",
      requiredCents: "10000",
      formattedRequiredAmount: "USD 100.00",
    },
    totals: {
      grossAllocatedCents: "10000",
      formattedGrossAllocated: "USD 100.00",
      clearedAllocatedCents: "10000",
      formattedClearedAllocated: "USD 100.00",
      reversedCents: "0",
      formattedReversed: "USD 0.00",
      netClearedCents: "10000",
      formattedNetCleared: "USD 100.00",
    },
    fullWaiverPresent: false,
    requirementSatisfied: true,
    evidenceConflictDetected: false,
    managementState: "satisfied",
    ...overrides,
  };
}

function receipt(overrides: Partial<ReceiptViewModel> = {}): ReceiptViewModel {
  return {
    receiptId: "00000000-0000-4000-8000-000000000601",
    advertiserId: "00000000-0000-4000-8000-000000000201",
    advertiserName: "Atlas Dental",
    grossAmount: {
      cents: "10000",
      currency: "USD",
      formatted: "USD 100.00",
    },
    paymentMethod: "ach",
    receivedAt: "2026-01-01T10:00:00Z",
    receivedAtDisplay: "Jan 1, 2026, 10:00 AM",
    cleared: true,
    clearedAt: "2026-01-01T10:30:00Z",
    clearedAtDisplay: "Jan 1, 2026, 10:30 AM",
    totalAllocated: {
      cents: "10000",
      currency: "USD",
      formatted: "USD 100.00",
    },
    remainingAllocatable: {
      cents: "0",
      currency: "USD",
      formatted: "USD 0.00",
    },
    allocationCount: 1,
    allocationState: "fully_allocated",
    ...overrides,
  };
}

function allocation(overrides: Partial<AllocationViewModel> = {}): AllocationViewModel {
  return {
    paymentAllocationId: "00000000-0000-4000-8000-000000000701",
    receiptId: "00000000-0000-4000-8000-000000000601",
    placementId: "00000000-0000-4000-8000-000000000101",
    paymentRequirementId: "00000000-0000-4000-8000-000000000501",
    advertiserId: "00000000-0000-4000-8000-000000000201",
    advertiserName: "Atlas Dental",
    campaignId: "00000000-0000-4000-8000-000000000301",
    campaignName: "Spring Campaign",
    campaignSlotId: "00000000-0000-4000-8000-000000000401",
    slotIdentifier: "A-01",
    allocatedAmount: {
      cents: "10000",
      currency: "USD",
      formatted: "USD 100.00",
    },
    receiptCleared: true,
    clearedAt: "2026-01-01T10:30:00Z",
    clearedAtDisplay: "Jan 1, 2026, 10:30 AM",
    reversedAmount: {
      cents: "0",
      currency: "USD",
      formatted: "USD 0.00",
    },
    remainingReversibleAmount: {
      cents: "10000",
      currency: "USD",
      formatted: "USD 100.00",
    },
    reversalCount: 0,
    allocationCreatedAt: "2026-01-01T10:15:00Z",
    allocationCreatedAtDisplay: "Jan 1, 2026, 10:15 AM",
    reversalState: "none",
    ...overrides,
  };
}

function pageData(overrides: Partial<FinancialManagementPageData> = {}): FinancialManagementPageData {
  const placements = overrides.placements ?? [placement()];
  const receipts = overrides.receipts ?? [receipt()];
  const allocations = overrides.allocations ?? [allocation()];

  return {
    placements,
    receipts,
    allocations,
    advertiserOptions: overrides.advertiserOptions ?? [
      {
        advertiserId: "00000000-0000-4000-8000-000000000201",
        advertiserName: "Atlas Dental",
      },
    ],
    summary: overrides.summary ?? {
      placementCount: placements.length,
      requirementMissingCount: placements.filter((row) => row.managementState === "requirement_missing").length,
      satisfiedCount: placements.filter((row) => row.requirementSatisfied).length,
      waiverCount: placements.filter((row) => row.fullWaiverPresent).length,
      evidenceConflictCount: placements.filter((row) => row.evidenceConflictDetected).length,
      receiptCount: receipts.length,
      unclearedReceiptCount: receipts.filter((row) => !row.cleared).length,
      allocatableReceiptCount: receipts.filter((row) => row.remainingAllocatable.cents !== "0").length,
      allocationCount: allocations.length,
      reversibleAllocationCount: allocations.filter((row) => row.remainingReversibleAmount.cents !== "0").length,
    },
    emptyState: overrides.emptyState ?? {
      placements: placements.length === 0,
      receipts: receipts.length === 0,
      allocations: allocations.length === 0,
      advertiserOptions: (overrides.advertiserOptions ?? [{ advertiserId: "x", advertiserName: "x" }]).length === 0,
      hasAnyData: placements.length > 0 || receipts.length > 0 || allocations.length > 0 || (overrides.advertiserOptions ?? [{ advertiserId: "x", advertiserName: "x" }]).length > 0,
    },
  };
}

describe("payments page", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    mocks.loadFinancialManagementPageData.mockResolvedValue(pageData());
  });

  it("calls the accepted loader exactly once and does not call Supabase directly", async () => {
    await PaymentsPage();

    expect(mocks.loadFinancialManagementPageData).toHaveBeenCalledTimes(1);
    expect(mocks.createClient).not.toHaveBeenCalled();
  });

  it("does not convert loader failures into empty data and allows redirect propagation", async () => {
    const redirectError = new Error("REDIRECT:/payments?error=unauthorized");
    mocks.loadFinancialManagementPageData.mockRejectedValueOnce(redirectError);
    await expect(PaymentsPage()).rejects.toBe(redirectError);

    const failure = new Error("APPLICATION_QUERY_FAILED");
    mocks.loadFinancialManagementPageData.mockRejectedValueOnce(failure);
    await expect(PaymentsPage()).rejects.toBe(failure);
  });

  it("renders all summary counts including zero values and no unsupported totals", async () => {
    mocks.loadFinancialManagementPageData.mockResolvedValueOnce(pageData({
      placements: [],
      receipts: [],
      allocations: [],
      advertiserOptions: [],
      summary: {
        placementCount: 0,
        requirementMissingCount: 0,
        satisfiedCount: 0,
        waiverCount: 0,
        evidenceConflictCount: 2,
        receiptCount: 0,
        unclearedReceiptCount: 0,
        allocatableReceiptCount: 0,
        allocationCount: 0,
        reversibleAllocationCount: 0,
      },
      emptyState: {
        placements: true,
        receipts: true,
        allocations: true,
        advertiserOptions: true,
        hasAnyData: false,
      },
    }));

    const html = renderToStaticMarkup(await PaymentsPage());

    for (const label of [
      "Placement count",
      "Missing requirement count",
      "Satisfied count",
      "Waiver count",
      "Evidence conflict count",
      "Receipt count",
      "Uncleared receipt count",
      "Allocatable receipt count",
      "Allocation count",
      "Reversible allocation count",
    ]) {
      expect(html).toContain(label);
    }
    expect(html).toContain("2");
    expect(html).toContain("border-red-300");
    expect(html).toContain(">0<");
    expect(html).not.toContain("production-readiness");
    expect(html).not.toContain("collection rate");
    expect(html).not.toContain("monetary total");
  });

  it("renders every placement management state label and keeps conflict records unsatisfied", async () => {
    const placements: PlacementFinancialStatusViewModel[] = [
      placement({ placementId: "...111", managementState: "evidence_conflict", evidenceConflictDetected: true, requirementSatisfied: false }),
      placement({ placementId: "...112", managementState: "requirement_missing", requirement: { present: false, paymentRequirementId: null, requiredCents: null, formattedRequiredAmount: null }, requirementSatisfied: false, totals: {
        grossAllocatedCents: "0", formattedGrossAllocated: "USD 0.00", clearedAllocatedCents: "0", formattedClearedAllocated: "USD 0.00", reversedCents: "0", formattedReversed: "USD 0.00", netClearedCents: "0", formattedNetCleared: "USD 0.00",
      } }),
      placement({ placementId: "...113", managementState: "waived", fullWaiverPresent: true, requirementSatisfied: true }),
      placement({ placementId: "...114", managementState: "satisfied", requirementSatisfied: true }),
      placement({ placementId: "...115", managementState: "partially_satisfied", requirementSatisfied: false }),
      placement({ placementId: "...116", managementState: "allocated_uncleared", requirementSatisfied: false, totals: {
        grossAllocatedCents: "2000", formattedGrossAllocated: "USD 20.00", clearedAllocatedCents: "0", formattedClearedAllocated: "USD 0.00", reversedCents: "0", formattedReversed: "USD 0.00", netClearedCents: "0", formattedNetCleared: "USD 0.00",
      } }),
      placement({ placementId: "...117", managementState: "unpaid", requirementSatisfied: false }),
      placement({ placementId: "...118", placementStatus: "canceled", managementState: "unpaid", requirementSatisfied: false }),
    ];

    mocks.loadFinancialManagementPageData.mockResolvedValueOnce(pageData({ placements }));
    const html = renderToStaticMarkup(await PaymentsPage());

    for (const text of [
      "Evidence conflict",
      "Requirement missing",
      "Payment waived",
      "Satisfied",
      "Partially satisfied",
      "Allocated, not cleared",
      "Unpaid",
      "Evidence conflict: financial evidence requires administrative review.",
      "Required amount",
      "Not set",
      "historical financial evidence",
    ]) {
      expect(html).toContain(text);
    }

    const conflictSegment = html.slice(
      html.indexOf("Evidence conflict: financial evidence requires administrative review."),
      html.indexOf("Financial management state", html.indexOf("Evidence conflict: financial evidence requires administrative review.")) + 200,
    );
    expect(conflictSegment).not.toContain("Satisfied");
    expect(html).not.toContain("waiver reason");
  });

  it("renders receipt labels, states, timestamp nullability, and formatted amounts", async () => {
    const receipts: ReceiptViewModel[] = [
      receipt({ receiptId: "...211", paymentMethod: "cash", cleared: false, clearedAt: null, clearedAtDisplay: null, allocationState: "unallocated", totalAllocated: { cents: "0", currency: "USD", formatted: "USD 0.00" }, remainingAllocatable: { cents: "10000", currency: "USD", formatted: "USD 100.00" }, allocationCount: 0 }),
      receipt({ receiptId: "...212", paymentMethod: "check", allocationState: "partially_allocated", totalAllocated: { cents: "2500", currency: "USD", formatted: "USD 25.00" }, remainingAllocatable: { cents: "7500", currency: "USD", formatted: "USD 75.00" } }),
      receipt({ receiptId: "...213", paymentMethod: "ach", allocationState: "fully_allocated" }),
      receipt({ receiptId: "...214", paymentMethod: "card", allocationState: "fully_allocated" }),
      receipt({ receiptId: "...215", paymentMethod: "money_order", allocationState: "fully_allocated" }),
      receipt({ receiptId: "...216", paymentMethod: "other", allocationState: "fully_allocated" }),
    ];

    mocks.loadFinancialManagementPageData.mockResolvedValueOnce(pageData({ receipts }));
    const html = renderToStaticMarkup(await PaymentsPage());

    for (const text of [
      "Cash",
      "Check",
      "ACH",
      "Card",
      "Money order",
      "Other",
      "Unallocated",
      "Partially allocated",
      "Fully allocated",
      "Not cleared",
      "USD 100.00",
      "USD 25.00",
      "USD 75.00",
    ]) {
      expect(html).toContain(text);
    }

    expect(html).not.toContain("receipt reference");
    expect(html).not.toContain("clearing identity");
  });

  it("renders allocation labels and all reversal states with cleared and uncleared records", async () => {
    const allocations: AllocationViewModel[] = [
      allocation({ paymentAllocationId: "...311", receiptCleared: false, clearedAt: null, clearedAtDisplay: null, reversalState: "none", reversedAmount: { cents: "0", currency: "USD", formatted: "USD 0.00" }, remainingReversibleAmount: { cents: "10000", currency: "USD", formatted: "USD 100.00" }, reversalCount: 0 }),
      allocation({ paymentAllocationId: "...312", reversalState: "partially_reversed", reversedAmount: { cents: "3000", currency: "USD", formatted: "USD 30.00" }, remainingReversibleAmount: { cents: "7000", currency: "USD", formatted: "USD 70.00" }, reversalCount: 1 }),
      allocation({ paymentAllocationId: "...313", reversalState: "fully_reversed", reversedAmount: { cents: "10000", currency: "USD", formatted: "USD 100.00" }, remainingReversibleAmount: { cents: "0", currency: "USD", formatted: "USD 0.00" }, reversalCount: 2, campaignName: "Canceled Campaign" }),
    ];

    mocks.loadFinancialManagementPageData.mockResolvedValueOnce(pageData({ allocations }));
    const html = renderToStaticMarkup(await PaymentsPage());

    for (const text of [
      "Receipt clearance state",
      "No reversals",
      "Partially reversed",
      "Fully reversed",
      "Not cleared",
      "Reversal count",
      "USD 30.00",
      "USD 70.00",
    ]) {
      expect(html).toContain(text);
    }

    expect(html).not.toContain("reversal reason");
    expect(html).not.toContain("actor");
  });

  it("renders distinct empty states for placements, receipts, allocations, and the full workspace", async () => {
    mocks.loadFinancialManagementPageData.mockResolvedValueOnce(pageData({
      placements: [],
      receipts: [],
      allocations: [],
      advertiserOptions: [
        { advertiserId: "00000000-0000-4000-8000-000000009999", advertiserName: "Only for count" },
      ],
      summary: {
        placementCount: 0,
        requirementMissingCount: 0,
        satisfiedCount: 0,
        waiverCount: 0,
        evidenceConflictCount: 0,
        receiptCount: 0,
        unclearedReceiptCount: 0,
        allocatableReceiptCount: 0,
        allocationCount: 0,
        reversibleAllocationCount: 0,
      },
      emptyState: {
        placements: true,
        receipts: true,
        allocations: true,
        advertiserOptions: false,
        hasAnyData: true,
      },
    }));

    const html = renderToStaticMarkup(await PaymentsPage());

    expect(html).toContain("Payments");
    expect(html).toContain("Financial management overview");
    expect(html).toContain("No active or historically evidenced placements are available for financial management.");
    expect(html).toContain("No payment receipts have been recorded.");
    expect(html).toContain("1 advertiser option is available for future receipt recording.");
    expect(html).toContain("No receipt funds have been allocated to placement requirements.");
    expect(html).toContain("Placement count");
  });

  it("excludes sensitive sentinels and raw IDs from rendered HTML", async () => {
    const sentinels = {
      receiptId: "11111111-1111-4111-8111-111111111111",
      allocationId: "22222222-2222-4222-8222-222222222222",
      requirementId: "33333333-3333-4333-8333-333333333333",
      placementId: "44444444-4444-4444-8444-444444444444",
      advertiserId: "55555555-5555-4555-8555-555555555555",
      campaignId: "66666666-6666-4666-8666-666666666666",
      slotId: "77777777-7777-4777-8777-777777777777",
      operationId: "OPERATION-SENTINEL-DO-NOT-RENDER",
      receiptReference: "RECEIPT-REFERENCE-SENTINEL",
      clearanceReference: "CLEARANCE-REFERENCE-SENTINEL",
      reversalReason: "REVERSAL-REASON-SENTINEL",
      waiverReason: "WAIVER-REASON-SENTINEL",
      membership: "MEMBERSHIP-SENTINEL",
      user: "USER-SENTINEL",
      audit: "AUDIT-SENTINEL",
      storagePath: "bucket/private/path/sentinel.pdf",
      rawError: "PGRST116: secret details",
    };

    mocks.loadFinancialManagementPageData.mockResolvedValueOnce(pageData({
      placements: [placement({
        placementId: sentinels.placementId,
        advertiserId: sentinels.advertiserId,
        campaignId: sentinels.campaignId,
        campaignSlotId: sentinels.slotId,
        requirement: {
          present: true,
          paymentRequirementId: sentinels.requirementId,
          requiredCents: "10000",
          formattedRequiredAmount: "USD 100.00",
        },
      })],
      receipts: [receipt({
        receiptId: sentinels.receiptId,
        advertiserId: sentinels.advertiserId,
      })],
      allocations: [allocation({
        paymentAllocationId: sentinels.allocationId,
        receiptId: sentinels.receiptId,
        placementId: sentinels.placementId,
        paymentRequirementId: sentinels.requirementId,
        advertiserId: sentinels.advertiserId,
        campaignId: sentinels.campaignId,
        campaignSlotId: sentinels.slotId,
      })],
      advertiserOptions: [{ advertiserId: sentinels.advertiserId, advertiserName: "Safe Name" }],
    }));

    const html = renderToStaticMarkup(await PaymentsPage());

    for (const forbidden of Object.values(sentinels)) {
      expect(html).not.toContain(forbidden);
    }
  });

  it("remains entirely read-only without forms, buttons, mutation controls, or mutation text", async () => {
    const html = renderToStaticMarkup(await PaymentsPage());

    expect(html).not.toContain("<form");
    expect(html).not.toContain("<button");
    expect(html).not.toContain("type=\"hidden\"");
    expect(html).not.toContain("action=");

    for (const forbiddenText of [
      "Record payment",
      "Clear receipt",
      "Allocate payment",
      "Allocate receipt",
      "Refund",
      "Dispute",
      "Chargeback",
      "Waive payment",
    ]) {
      expect(html).not.toContain(forbiddenText);
    }
  });

  it("renders accessible page and section headings with meaningful labels", async () => {
    const html = renderToStaticMarkup(await PaymentsPage());

    for (const text of [
      "<h1",
      "Payments",
      "Placement payment status",
      "Receipt summaries",
      "Allocation summaries",
      "Financial management state",
      "Payment method",
      "Reversal state",
    ]) {
      expect(html).toContain(text);
    }
  });
});

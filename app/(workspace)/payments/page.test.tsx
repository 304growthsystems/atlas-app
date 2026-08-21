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
  loadPaymentNavigationFocus: vi.fn(),
  createClient: vi.fn(),
  ensureForm: vi.fn(),
  receiptForm: vi.fn(),
  clearForm: vi.fn(),
  allocateForm: vi.fn(),
  reversalForm: vi.fn(),
  waiverForm: vi.fn(),
  confirmSaleForm: vi.fn(),
}));

vi.mock("@/components/application-shell/direct-mail-boundary", () => ({
  requireDirectMailAccess: vi.fn().mockResolvedValue(undefined),
}));

vi.mock("@/lib/view-models/financial-management", () => ({
  loadFinancialManagementPageData: mocks.loadFinancialManagementPageData,
  loadPaymentNavigationFocus: mocks.loadPaymentNavigationFocus,
}));

vi.mock("@/lib/supabase/server", () => ({
  createClient: mocks.createClient,
}));

vi.mock("@/components/payments/ensure-payment-requirement-form", () => ({
  EnsurePaymentRequirementForm: (props: unknown) => {
    mocks.ensureForm(props);
    return <div>Requirement control</div>;
  },
}));

vi.mock("@/components/payments/record-payment-receipt-form", () => ({
  RecordPaymentReceiptForm: (props: unknown) => {
    mocks.receiptForm(props);
    return <div>Receipt recording control</div>;
  },
}));

vi.mock("@/components/payments/clear-payment-receipt-form", () => ({
  ClearPaymentReceiptForm: (props: unknown) => {
    mocks.clearForm(props);
    return <div>Receipt clearance control</div>;
  },
}));

vi.mock("@/components/payments/allocate-payment-receipt-form", () => ({
  AllocatePaymentReceiptForm: (props: unknown) => {
    mocks.allocateForm(props);
    return <div>Receipt allocation control</div>;
  },
}));

vi.mock("@/components/payments/record-payment-allocation-reversal-form", () => ({
  RecordPaymentAllocationReversalForm: (props: unknown) => {
    mocks.reversalForm(props);
    return <div>Allocation reversal control</div>;
  },
}));

vi.mock("@/components/payments/waive-payment-requirement-form", () => ({
  WaivePaymentRequirementForm: (props: unknown) => {
    mocks.waiverForm(props);
    return <div>Full waiver control</div>;
  },
}));

vi.mock("@/components/campaigns/confirm-sale-form", () => ({
  ConfirmSaleForm: (props: unknown) => {
    mocks.confirmSaleForm(props);
    return <div>Confirm Sale control</div>;
  },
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
    canWaivePaymentRequirements: overrides.canWaivePaymentRequirements ?? false,
    canConfirmSales: overrides.canConfirmSales ?? false,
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
    mocks.loadPaymentNavigationFocus.mockResolvedValue(null);
  });

  it("calls the accepted loader exactly once and does not call Supabase directly", async () => {
    await PaymentsPage();

    expect(mocks.loadFinancialManagementPageData).toHaveBeenCalledTimes(1);
    expect(mocks.createClient).not.toHaveBeenCalled();
  });

  it("focuses every authoritative allocation candidate and preselects the Placement", async () => {
    const focusedPlacement = placement({
      requirementSatisfied: false,
      managementState: "unpaid",
      totals: {
        grossAllocatedCents: "0",
        formattedGrossAllocated: "USD 0.00",
        clearedAllocatedCents: "0",
        formattedClearedAllocated: "USD 0.00",
        reversedCents: "0",
        formattedReversed: "USD 0.00",
        netClearedCents: "0",
        formattedNetCleared: "USD 0.00",
      },
    });
    const secondReceiptId = "00000000-0000-4000-8000-000000000602";
    const focusedReceipts = [
      receipt({
        totalAllocated: { cents: "0", currency: "USD", formatted: "USD 0.00" },
        remainingAllocatable: { cents: "10000", currency: "USD", formatted: "USD 100.00" },
        allocationCount: 0,
        allocationState: "unallocated",
      }),
      receipt({
        receiptId: secondReceiptId,
        totalAllocated: { cents: "0", currency: "USD", formatted: "USD 0.00" },
        remainingAllocatable: { cents: "10000", currency: "USD", formatted: "USD 100.00" },
        allocationCount: 0,
        allocationState: "unallocated",
      }),
    ];
    mocks.loadFinancialManagementPageData.mockResolvedValueOnce(pageData({
      placements: [focusedPlacement],
      receipts: focusedReceipts,
    }));
    mocks.loadPaymentNavigationFocus.mockResolvedValueOnce({
      actionCode: "financial_receipt_allocate",
      placementId: focusedPlacement.placementId,
      receiptIds: focusedReceipts.map((row) => row.receiptId),
    });

    const focus = `ccn1_${"d".repeat(64)}`;
    const html = renderToStaticMarkup(await PaymentsPage({
      searchParams: Promise.resolve({ focus }),
    }));

    expect(mocks.loadPaymentNavigationFocus).toHaveBeenCalledWith(focus);
    expect(html.match(/Resolution candidate from Command Center/g)).toHaveLength(2);
    expect(html).toContain("Opened from Command Center");
    expect(mocks.allocateForm).toHaveBeenCalledTimes(2);
    for (const [props] of mocks.allocateForm.mock.calls) {
      expect(props).toEqual(expect.objectContaining({
        initialPlacementId: focusedPlacement.placementId,
      }));
    }
    expect(html.replace(/<[^>]+>/g, " ")).not.toContain(focusedPlacement.placementId);
  });

  it("fails forged and stale focus references closed without exposing context", async () => {
    const focus = `ccn1_${"f".repeat(64)}`;
    const staleHtml = renderToStaticMarkup(await PaymentsPage({
      searchParams: Promise.resolve({ focus }),
    }));
    expect(staleHtml).toContain("focused payment item is no longer available");
    expect(staleHtml).not.toContain(focus);

    mocks.loadPaymentNavigationFocus.mockResolvedValueOnce({
      actionCode: "financial_receipt_clear",
      placementId: placement().placementId,
      receiptIds: [receipt().receiptId],
    });
    const racedHtml = renderToStaticMarkup(await PaymentsPage({
      searchParams: Promise.resolve({ focus }),
    }));
    expect(racedHtml).toContain("focused payment item is no longer available");
    expect(racedHtml).not.toContain("Resolution candidate from Command Center");

    await PaymentsPage({
      searchParams: Promise.resolve({ focus: "tampered" }),
    });
    expect(mocks.loadPaymentNavigationFocus).toHaveBeenCalledTimes(2);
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

  it("renders a requirement control only for eligible requirement-missing placements", async () => {
    mocks.loadFinancialManagementPageData.mockResolvedValueOnce(pageData({
      placements: [
        placement({
          placementId: "00000000-0000-4000-8000-000000000111",
          managementState: "requirement_missing",
          requirement: {
            present: false,
            paymentRequirementId: null,
            requiredCents: null,
            formattedRequiredAmount: null,
          },
          requirementSatisfied: false,
        }),
        placement({
          placementId: "00000000-0000-4000-8000-000000000112",
          managementState: "requirement_missing",
          requirement: {
            present: false,
            paymentRequirementId: null,
            requiredCents: null,
            formattedRequiredAmount: null,
          },
          requirementSatisfied: false,
          evidenceConflictDetected: true,
        }),
        placement({
          placementId: "00000000-0000-4000-8000-000000000113",
          managementState: "unpaid",
          requirementSatisfied: false,
        }),
      ],
    }));

    const html = renderToStaticMarkup(await PaymentsPage());

    expect(html).toContain("Requirement control");
    expect(mocks.ensureForm).toHaveBeenCalledTimes(1);
    expect(mocks.ensureForm).toHaveBeenCalledWith({
      placementId: "00000000-0000-4000-8000-000000000111",
      advertiserName: "Atlas Dental",
      campaignName: "Spring Campaign",
      slotIdentifier: "A-01",
      formattedSalePrice: "USD 100.00",
    });
  });

  it("does not render a requirement control for conflicts or existing requirements", async () => {
    mocks.loadFinancialManagementPageData.mockResolvedValueOnce(pageData({
      placements: [
        placement({ evidenceConflictDetected: true }),
        placement({
          managementState: "requirement_missing",
          requirement: {
            present: true,
            paymentRequirementId: "00000000-0000-4000-8000-000000000901",
            requiredCents: "10000",
            formattedRequiredAmount: "USD 100.00",
          },
          requirementSatisfied: false,
        }),
      ],
    }));

    renderToStaticMarkup(await PaymentsPage());

    expect(mocks.ensureForm).not.toHaveBeenCalled();
  });

  it("offers Confirm Sale only to a confirmation-capable user with a satisfied reserved placement", async () => {
    mocks.loadFinancialManagementPageData.mockResolvedValueOnce(pageData({
      canConfirmSales: true,
      placements: [placement({
        placementStatus: "reserved",
        requirementSatisfied: true,
        evidenceConflictDetected: false,
      })],
    }));

    const html = renderToStaticMarkup(await PaymentsPage());

    expect(html).toContain("Confirm Sale control");
    expect(mocks.confirmSaleForm).toHaveBeenCalledWith({
      placementId: "00000000-0000-4000-8000-000000000101",
      advertiserName: "Atlas Dental",
      slotIdentifier: "A-01",
    });
  });

  it("does not offer Confirm Sale to Finance, unpaid, conflicted, or non-reserved rows", async () => {
    mocks.loadFinancialManagementPageData.mockResolvedValueOnce(pageData({
      canConfirmSales: false,
      placements: [placement()],
    }));
    renderToStaticMarkup(await PaymentsPage());
    expect(mocks.confirmSaleForm).not.toHaveBeenCalled();

    for (const row of [
      placement({ requirementSatisfied: false }),
      placement({ evidenceConflictDetected: true }),
      placement({ placementStatus: "confirmed" }),
    ]) {
      vi.clearAllMocks();
      mocks.loadFinancialManagementPageData.mockResolvedValueOnce(pageData({
        canConfirmSales: true,
        placements: [row],
      }));
      renderToStaticMarkup(await PaymentsPage());
      expect(mocks.confirmSaleForm).not.toHaveBeenCalled();
    }
  });

  it.each(["Owner", "Administrator"])("renders the waiver form for an eligible %s capability", async () => {
    mocks.loadFinancialManagementPageData.mockResolvedValueOnce(pageData({
      canWaivePaymentRequirements: true,
      placements: [placement({
        placementStatus: "reserved",
        managementState: "unpaid",
        requirementSatisfied: false,
        fullWaiverPresent: false,
        evidenceConflictDetected: false,
        totals: {
          grossAllocatedCents: "0",
          formattedGrossAllocated: "USD 0.00",
          clearedAllocatedCents: "0",
          formattedClearedAllocated: "USD 0.00",
          reversedCents: "0",
          formattedReversed: "USD 0.00",
          netClearedCents: "0",
          formattedNetCleared: "USD 0.00",
        },
      })],
    }));

    const html = renderToStaticMarkup(await PaymentsPage());

    expect(html).toContain("Full waiver control");
    expect(mocks.waiverForm).toHaveBeenCalledTimes(1);
    expect(mocks.waiverForm).toHaveBeenCalledWith({
      placementId: "00000000-0000-4000-8000-000000000101",
      advertiserName: "Atlas Dental",
      campaignName: "Spring Campaign",
      slotIdentifier: "A-01",
      formattedRequiredAmount: "USD 100.00",
      formattedNetClearedAmount: "USD 0.00",
    });
    expect(Object.keys(mocks.waiverForm.mock.calls[0][0]).sort()).toEqual([
      "advertiserName",
      "campaignName",
      "formattedNetClearedAmount",
      "formattedRequiredAmount",
      "placementId",
      "slotIdentifier",
    ]);
  });

  it("keeps Finance in the workspace with all existing controls but renders no waiver component or copy", async () => {
    mocks.loadFinancialManagementPageData.mockResolvedValueOnce(pageData({
      canWaivePaymentRequirements: false,
      placements: [placement({
        placementStatus: "confirmed",
        managementState: "partially_satisfied",
        requirementSatisfied: false,
        totals: {
          grossAllocatedCents: "5000",
          formattedGrossAllocated: "USD 50.00",
          clearedAllocatedCents: "2500",
          formattedClearedAllocated: "USD 25.00",
          reversedCents: "0",
          formattedReversed: "USD 0.00",
          netClearedCents: "2500",
          formattedNetCleared: "USD 25.00",
        },
      })],
      receipts: [receipt({
        receiptId: "00000000-0000-4000-8000-000000000611",
        cleared: false,
        clearedAt: null,
        clearedAtDisplay: null,
        remainingAllocatable: { cents: "5000", currency: "USD", formatted: "USD 50.00" },
        allocationState: "partially_allocated",
      })],
    }));

    const html = renderToStaticMarkup(await PaymentsPage());

    expect(html).toContain("Receipt recording control");
    expect(html).toContain("Receipt clearance control");
    expect(html).toContain("Receipt allocation control");
    expect(html).toContain("Allocation reversal control");
    expect(mocks.waiverForm).not.toHaveBeenCalled();
    expect(html).not.toContain("Full waiver control");
    expect(html).not.toContain("Waiver reason");
    expect(html).not.toContain("Waive full requirement");
  });

  it("renders waiver controls for every accepted active management state", async () => {
    const placements = ([
      ["00000000-0000-4000-8000-000000000121", "unpaid", "reserved"],
      ["00000000-0000-4000-8000-000000000122", "partially_satisfied", "confirmed"],
      ["00000000-0000-4000-8000-000000000123", "allocated_uncleared", "reserved"],
    ] as const).map(([placementId, managementState, placementStatus]) => placement({
      placementId,
      managementState,
      placementStatus,
      requirementSatisfied: false,
    }));
    mocks.loadFinancialManagementPageData.mockResolvedValueOnce(pageData({
      canWaivePaymentRequirements: true,
      placements,
    }));

    renderToStaticMarkup(await PaymentsPage());

    expect(mocks.waiverForm).toHaveBeenCalledTimes(3);
    expect(mocks.waiverForm.mock.calls.map((call) => call[0].placementId)).toEqual(
      placements.map((row) => row.placementId),
    );
  });

  it("does not render waiver controls for missing, satisfied, waived, conflicted, unsupported, malformed, canceled, completed, or held records", async () => {
    mocks.loadFinancialManagementPageData.mockResolvedValueOnce(pageData({
      canWaivePaymentRequirements: true,
      placements: [
        placement({ managementState: "requirement_missing", requirement: { present: false, paymentRequirementId: null, requiredCents: null, formattedRequiredAmount: null }, requirementSatisfied: false }),
        placement({ managementState: "satisfied", requirementSatisfied: true }),
        placement({ managementState: "waived", fullWaiverPresent: true, requirementSatisfied: true }),
        placement({ managementState: "evidence_conflict", evidenceConflictDetected: true, requirementSatisfied: false }),
        placement({ managementState: "unpaid", requirementSatisfied: false, requirement: { present: true, paymentRequirementId: "bad", requiredCents: "10000", formattedRequiredAmount: "USD 100.00" } }),
        placement({ placementId: "bad", managementState: "unpaid", requirementSatisfied: false }),
        placement({ placementStatus: "canceled", managementState: "unpaid", requirementSatisfied: false }),
        placement({ placementStatus: "completed", managementState: "unpaid", requirementSatisfied: false }),
        placement({ placementStatus: "held", managementState: "unpaid", requirementSatisfied: false }),
      ],
    }));

    const html = renderToStaticMarkup(await PaymentsPage());

    expect(mocks.waiverForm).not.toHaveBeenCalled();
    expect(html).not.toContain("Full waiver control");
  });

  it("wires the receipt-recording form with only safe advertiser options", async () => {
    renderToStaticMarkup(await PaymentsPage());

    expect(mocks.receiptForm).toHaveBeenCalledTimes(1);
    expect(mocks.receiptForm).toHaveBeenCalledWith({
      advertiserOptions: [
        {
          advertiserId: "00000000-0000-4000-8000-000000000201",
          advertiserName: "Atlas Dental",
        },
      ],
    });
    expect(Object.keys(mocks.receiptForm.mock.calls[0][0])).toEqual(["advertiserOptions"]);
  });

  it("renders clearance controls only for uncleared receipts", async () => {
    mocks.loadFinancialManagementPageData.mockResolvedValueOnce(pageData({
      receipts: [
        receipt({
          receiptId: "00000000-0000-4000-8000-000000000611",
          cleared: false,
          clearedAt: null,
          clearedAtDisplay: null,
        }),
        receipt({
          receiptId: "00000000-0000-4000-8000-000000000612",
          cleared: true,
        }),
      ],
    }));

    const html = renderToStaticMarkup(await PaymentsPage());

    expect(html).toContain("Receipt clearance control");
    expect(mocks.clearForm).toHaveBeenCalledTimes(1);
    expect(mocks.clearForm).toHaveBeenCalledWith({
      receiptId: "00000000-0000-4000-8000-000000000611",
      advertiserName: "Atlas Dental",
      formattedGrossAmount: "USD 100.00",
      receivedAtDisplay: "Jan 1, 2026, 10:00 AM",
    });
  });

  it("renders allocation controls only for allocatable receipts with eligible same-advertiser active placements", async () => {
    const advertiserId = "00000000-0000-4000-8000-000000000201";
    const otherAdvertiserId = "00000000-0000-4000-8000-000000000299";

    mocks.loadFinancialManagementPageData.mockResolvedValueOnce(pageData({
      placements: [
        placement({
          placementId: "00000000-0000-4000-8000-000000000711",
          advertiserId,
          placementStatus: "reserved",
          managementState: "unpaid",
          requirement: {
            present: true,
            paymentRequirementId: "00000000-0000-4000-8000-000000000811",
            requiredCents: "10000",
            formattedRequiredAmount: "USD 100.00",
          },
          fullWaiverPresent: false,
          requirementSatisfied: false,
          evidenceConflictDetected: false,
        }),
        placement({
          placementId: "00000000-0000-4000-8000-000000000712",
          advertiserId,
          placementStatus: "held",
          managementState: "partially_satisfied",
          totals: {
            grossAllocatedCents: "5000",
            formattedGrossAllocated: "USD 50.00",
            clearedAllocatedCents: "3000",
            formattedClearedAllocated: "USD 30.00",
            reversedCents: "0",
            formattedReversed: "USD 0.00",
            netClearedCents: "3000",
            formattedNetCleared: "USD 30.00",
          },
          requirement: {
            present: true,
            paymentRequirementId: "00000000-0000-4000-8000-000000000812",
            requiredCents: "10000",
            formattedRequiredAmount: "USD 100.00",
          },
          fullWaiverPresent: false,
          requirementSatisfied: false,
          evidenceConflictDetected: false,
        }),
        placement({
          placementId: "00000000-0000-4000-8000-000000000713",
          advertiserId,
          placementStatus: "confirmed",
          managementState: "allocated_uncleared",
          totals: {
            grossAllocatedCents: "4000",
            formattedGrossAllocated: "USD 40.00",
            clearedAllocatedCents: "0",
            formattedClearedAllocated: "USD 0.00",
            reversedCents: "0",
            formattedReversed: "USD 0.00",
            netClearedCents: "0",
            formattedNetCleared: "USD 0.00",
          },
          requirement: {
            present: true,
            paymentRequirementId: "00000000-0000-4000-8000-000000000813",
            requiredCents: "10000",
            formattedRequiredAmount: "USD 100.00",
          },
          fullWaiverPresent: false,
          requirementSatisfied: false,
          evidenceConflictDetected: false,
        }),
        placement({ placementId: "00000000-0000-4000-8000-000000000714", advertiserId: otherAdvertiserId, managementState: "unpaid", requirementSatisfied: false, requirement: { present: true, paymentRequirementId: "00000000-0000-4000-8000-000000000814", requiredCents: "10000", formattedRequiredAmount: "USD 100.00" } }),
        placement({ placementId: "00000000-0000-4000-8000-000000000715", advertiserId, salePrice: { cents: "10000", currency: "CAD", formatted: "CAD 100.00" }, managementState: "unpaid", requirementSatisfied: false, requirement: { present: true, paymentRequirementId: "00000000-0000-4000-8000-000000000815", requiredCents: "10000", formattedRequiredAmount: "CAD 100.00" } }),
        placement({ placementId: "00000000-0000-4000-8000-000000000716", advertiserId, requirement: { present: false, paymentRequirementId: null, requiredCents: null, formattedRequiredAmount: null }, managementState: "requirement_missing", requirementSatisfied: false }),
        placement({ placementId: "00000000-0000-4000-8000-000000000717", advertiserId, managementState: "satisfied", requirementSatisfied: true }),
        placement({ placementId: "00000000-0000-4000-8000-000000000718", advertiserId, managementState: "waived", fullWaiverPresent: true, requirementSatisfied: true }),
        placement({ placementId: "00000000-0000-4000-8000-000000000719", advertiserId, managementState: "evidence_conflict", evidenceConflictDetected: true, requirementSatisfied: false }),
        placement({ placementId: "00000000-0000-4000-8000-000000000720", advertiserId, placementStatus: "canceled", managementState: "unpaid", requirementSatisfied: false, requirement: { present: true, paymentRequirementId: "00000000-0000-4000-8000-000000000820", requiredCents: "10000", formattedRequiredAmount: "USD 100.00" } }),
        placement({ placementId: "00000000-0000-4000-8000-000000000721", advertiserId, placementStatus: "completed", managementState: "unpaid", requirementSatisfied: false, requirement: { present: true, paymentRequirementId: "00000000-0000-4000-8000-000000000821", requiredCents: "10000", formattedRequiredAmount: "USD 100.00" } }),
      ],
      receipts: [
        receipt({
          receiptId: "00000000-0000-4000-8000-000000000901",
          advertiserId,
          cleared: false,
          clearedAt: null,
          clearedAtDisplay: null,
          remainingAllocatable: { cents: "2500", currency: "USD", formatted: "USD 25.00" },
          allocationState: "partially_allocated",
        }),
        receipt({
          receiptId: "00000000-0000-4000-8000-000000000902",
          advertiserId,
          remainingAllocatable: { cents: "0", currency: "USD", formatted: "USD 0.00" },
          allocationState: "fully_allocated",
        }),
      ],
    }));

    const html = renderToStaticMarkup(await PaymentsPage());

    expect(html).toContain("Receipt allocation control");
    expect(mocks.allocateForm).toHaveBeenCalledTimes(1);

    const call = mocks.allocateForm.mock.calls[0][0] as {
      receiptId: string;
      advertiserName: string;
      formattedRemainingAllocatable: string;
      receiptCleared: boolean;
      placementOptions: Array<{ placementId: string; managementState: string }>;
    };

    expect(call.receiptId).toBe("00000000-0000-4000-8000-000000000901");
    expect(call.advertiserName).toBe("Atlas Dental");
    expect(call.formattedRemainingAllocatable).toBe("USD 25.00");
    expect(call.receiptCleared).toBe(false);
    expect(call.placementOptions.map((option) => option.placementId)).toEqual([
      "00000000-0000-4000-8000-000000000711",
      "00000000-0000-4000-8000-000000000712",
      "00000000-0000-4000-8000-000000000713",
    ]);
    expect(call.placementOptions.map((option) => option.managementState)).toEqual([
      "unpaid",
      "partially_satisfied",
      "allocated_uncleared",
    ]);
  });

  it("shows a safe message when a receipt is allocatable but no compatible placement exists", async () => {
    mocks.loadFinancialManagementPageData.mockResolvedValueOnce(pageData({
      placements: [
        placement({
          advertiserId: "00000000-0000-4000-8000-000000000299",
          managementState: "unpaid",
          requirementSatisfied: false,
          requirement: {
            present: true,
            paymentRequirementId: "00000000-0000-4000-8000-000000000899",
            requiredCents: "10000",
            formattedRequiredAmount: "USD 100.00",
          },
        }),
      ],
      receipts: [
        receipt({
          remainingAllocatable: { cents: "5000", currency: "USD", formatted: "USD 50.00" },
          allocationState: "partially_allocated",
        }),
      ],
    }));

    const html = renderToStaticMarkup(await PaymentsPage());

    expect(html).toContain("No eligible same-advertiser payment requirements are currently available for allocation.");
    expect(mocks.allocateForm).not.toHaveBeenCalled();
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

  it("renders reversal controls only when remaining reversible amount is positive and keeps them on historical evidence", async () => {
    mocks.loadFinancialManagementPageData.mockResolvedValueOnce(pageData({
      allocations: [
        allocation({
          paymentAllocationId: "00000000-0000-4000-8000-000000000731",
          campaignName: "Canceled Campaign",
          remainingReversibleAmount: {
            cents: "1000",
            currency: "USD",
            formatted: "USD 10.00",
          },
          reversalState: "partially_reversed",
        }),
        allocation({
          paymentAllocationId: "00000000-0000-4000-8000-000000000732",
          remainingReversibleAmount: {
            cents: "0",
            currency: "USD",
            formatted: "USD 0.00",
          },
          reversalState: "fully_reversed",
        }),
      ],
    }));

    const html = renderToStaticMarkup(await PaymentsPage());

    expect(html).toContain("Allocation reversal control");
    expect(mocks.reversalForm).toHaveBeenCalledTimes(1);
    expect(mocks.reversalForm).toHaveBeenCalledWith({
      paymentAllocationId: "00000000-0000-4000-8000-000000000731",
      advertiserName: "Atlas Dental",
      campaignName: "Canceled Campaign",
      slotIdentifier: "A-01",
      formattedAllocatedAmount: "USD 100.00",
      formattedReversedAmount: "USD 0.00",
      formattedRemainingReversibleAmount: "USD 10.00",
    });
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

  it("preserves existing controls and keeps waiver controls absent without trusted capability", async () => {
    const html = renderToStaticMarkup(await PaymentsPage());

    expect(html).toContain("Receipt recording control");
    expect(mocks.receiptForm).toHaveBeenCalledTimes(1);
    expect(mocks.clearForm).not.toHaveBeenCalled();
    expect(mocks.waiverForm).not.toHaveBeenCalled();

    for (const forbiddenText of [
      "Waive payment",
      "Create waiver",
      "Waiver reason",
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

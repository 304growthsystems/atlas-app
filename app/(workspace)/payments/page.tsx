import type { Metadata } from "next";
import { ApplicationHeader } from "@/components/application-shell/application-header";
import { requireDirectMailAccess } from "@/components/application-shell/direct-mail-boundary";
import { PageContainer } from "@/components/application-shell/page-container";
import { AllocatePaymentReceiptForm } from "@/components/payments/allocate-payment-receipt-form";
import { ClearPaymentReceiptForm } from "@/components/payments/clear-payment-receipt-form";
import { EnsurePaymentRequirementForm } from "@/components/payments/ensure-payment-requirement-form";
import { RecordPaymentReceiptForm } from "@/components/payments/record-payment-receipt-form";
import { RecordPaymentAllocationReversalForm } from "@/components/payments/record-payment-allocation-reversal-form";
import { WaivePaymentRequirementForm } from "@/components/payments/waive-payment-requirement-form";
import { ConfirmSaleForm } from "@/components/campaigns/confirm-sale-form";
import {
  loadFinancialManagementPageData,
  loadPaymentNavigationFocus,
  type FinancialManagementSummary,
  type PlacementFinancialStatusViewModel,
  type ReceiptViewModel,
  type AllocationViewModel,
} from "@/lib/view-models/financial-management";
import { isCanonicalUuid } from "@/lib/validation";

export const metadata: Metadata = { title: "Payments" };

const managementStateLabels: Record<PlacementFinancialStatusViewModel["managementState"], string> = {
  evidence_conflict: "Evidence conflict",
  requirement_missing: "Requirement missing",
  waived: "Payment waived",
  satisfied: "Satisfied",
  partially_satisfied: "Partially satisfied",
  allocated_uncleared: "Allocated, not cleared",
  unpaid: "Unpaid",
};

const managementStateDescriptions: Record<PlacementFinancialStatusViewModel["managementState"], string> = {
  evidence_conflict: "Financial evidence requires administrative review.",
  requirement_missing: "No immutable payment requirement exists yet.",
  waived: "An authorized full-payment waiver satisfies the requirement.",
  satisfied: "Net cleared allocations satisfy the requirement.",
  partially_satisfied: "Some cleared value exists but does not meet the requirement.",
  allocated_uncleared: "Funds are allocated but do not count until receipt clearance.",
  unpaid: "No counted financial value or waiver satisfies the requirement.",
};

const paymentMethodLabels: Record<ReceiptViewModel["paymentMethod"], string> = {
  cash: "Cash",
  check: "Check",
  ach: "ACH",
  card: "Card",
  money_order: "Money order",
  other: "Other",
};

const receiptAllocationStateLabels: Record<ReceiptViewModel["allocationState"], string> = {
  unallocated: "Unallocated",
  partially_allocated: "Partially allocated",
  fully_allocated: "Fully allocated",
};

const reversalStateLabels: Record<AllocationViewModel["reversalState"], string> = {
  none: "No reversals",
  partially_reversed: "Partially reversed",
  fully_reversed: "Fully reversed",
};

const historicalPlacementStatuses = new Set<PlacementFinancialStatusViewModel["placementStatus"]>([
  "completed",
  "canceled",
]);

const allocatablePlacementManagementStates = new Set<PlacementFinancialStatusViewModel["managementState"]>([
  "unpaid",
  "partially_satisfied",
  "allocated_uncleared",
]);

const waiverEligiblePlacementStatuses = new Set<PlacementFinancialStatusViewModel["placementStatus"]>([
  "reserved",
  "confirmed",
]);

function canRenderRequirementControl(
  row: PlacementFinancialStatusViewModel,
): boolean {
  return row.managementState === "requirement_missing"
    && row.requirement.present === false
    && row.evidenceConflictDetected === false
    && isCanonicalUuid(row.placementId);
}

function canRenderClearanceControl(row: ReceiptViewModel): boolean {
  return row.cleared === false && isCanonicalUuid(row.receiptId);
}

function canRenderWaiverControl(
  canWaivePaymentRequirements: boolean,
  row: PlacementFinancialStatusViewModel,
): boolean {
  return canWaivePaymentRequirements
    && row.requirement.present === true
    && isCanonicalUuid(row.requirement.paymentRequirementId)
    && typeof row.requirement.formattedRequiredAmount === "string"
    && row.requirementSatisfied === false
    && row.fullWaiverPresent === false
    && row.evidenceConflictDetected === false
    && allocatablePlacementManagementStates.has(row.managementState)
    && waiverEligiblePlacementStatuses.has(row.placementStatus)
    && isCanonicalUuid(row.placementId);
}

function buildAllocationPlacementOptions(
  receipt: ReceiptViewModel,
  placements: PlacementFinancialStatusViewModel[],
) {
  return placements
    .filter((placement) => placement.advertiserId === receipt.advertiserId)
    .filter((placement) => placement.salePrice.currency === receipt.grossAmount.currency)
    .filter((placement) => placement.requirement.present === true)
    .filter((placement) => isCanonicalUuid(placement.requirement.paymentRequirementId))
    .filter((placement) => placement.evidenceConflictDetected === false)
    .filter((placement) => placement.fullWaiverPresent === false)
    .filter((placement) => placement.requirementSatisfied === false)
    .filter((placement) => allocatablePlacementManagementStates.has(placement.managementState))
    .filter((placement) => !historicalPlacementStatuses.has(placement.placementStatus))
    .filter((placement) => isCanonicalUuid(placement.placementId))
    .filter((placement) => typeof placement.requirement.formattedRequiredAmount === "string")
    .map((placement) => ({
      placementId: placement.placementId,
      campaignName: placement.campaignName,
      slotIdentifier: placement.slotIdentifier,
      managementState: placement.managementState as "unpaid" | "partially_satisfied" | "allocated_uncleared",
      formattedRequiredAmount: placement.requirement.formattedRequiredAmount as string,
      formattedNetClearedAmount: placement.totals.formattedNetCleared,
    }));
}

function canRenderAllocationControl(
  receipt: ReceiptViewModel,
  placementOptions: ReturnType<typeof buildAllocationPlacementOptions>,
): boolean {
  return receipt.remainingAllocatable.cents !== "0"
    && placementOptions.length > 0
    && isCanonicalUuid(receipt.receiptId);
}

function shouldShowNoEligiblePlacementMessage(
  receipt: ReceiptViewModel,
  placementOptions: ReturnType<typeof buildAllocationPlacementOptions>,
): boolean {
  return receipt.remainingAllocatable.cents !== "0" && placementOptions.length === 0;
}

function canRenderAllocationReversalControl(row: AllocationViewModel): boolean {
  return row.remainingReversibleAmount.cents !== "0"
    && isCanonicalUuid(row.paymentAllocationId);
}

export default async function PaymentsPage({
  searchParams = Promise.resolve({}),
}: {
  searchParams?: Promise<{ focus?: string | string[] }>;
} = {}) {
  await requireDirectMailAccess();
  const query = await searchParams;
  const page = await loadFinancialManagementPageData();
  const requestedFocus = typeof query.focus === "string"
    && /^ccn1_[0-9a-f]{64}$/.test(query.focus) ? query.focus : null;
  const resolvedFocus = requestedFocus
    ? await loadPaymentNavigationFocus(requestedFocus)
    : null;
  const focusedPlacement = resolvedFocus
    && page.placements.some((row) => row.placementId === resolvedFocus.placementId)
    ? resolvedFocus.placementId
    : null;
  const availableReceiptIds = new Set(page.receipts.map((row) => row.receiptId));
  const focusedReceiptIds = new Set(
    resolvedFocus?.receiptIds.filter((receiptId) => availableReceiptIds.has(receiptId)) ?? [],
  );
  const focusedPlacementRow = focusedPlacement
    ? page.placements.find((row) => row.placementId === focusedPlacement) ?? null
    : null;
  const focusControlsRemainEligible = resolvedFocus?.actionCode === "financial_receipt_clear"
    ? resolvedFocus.receiptIds.every((receiptId) => {
      const row = page.receipts.find((receipt) => receipt.receiptId === receiptId);
      return row ? canRenderClearanceControl(row) : false;
    })
    : resolvedFocus?.actionCode === "financial_receipt_allocate"
      ? resolvedFocus.receiptIds.every((receiptId) => {
        const row = page.receipts.find((receipt) => receipt.receiptId === receiptId);
        if (!row) return false;
        const options = buildAllocationPlacementOptions(row, page.placements);
        return canRenderAllocationControl(row, options)
          && options.some((option) => option.placementId === focusedPlacement);
      })
      : resolvedFocus?.actionCode === "financial_requirement_create"
        ? focusedPlacementRow !== null && canRenderRequirementControl(focusedPlacementRow)
        : resolvedFocus?.actionCode === "financial_resolve";
  const focusAvailable = focusedPlacement !== null
    && focusedReceiptIds.size === (resolvedFocus?.receiptIds.length ?? 0)
    && focusControlsRemainEligible === true;
  const advertiserOptionCount = page.advertiserOptions.length;

  return (
    <>
      <ApplicationHeader title="Payments" />
      <PageContainer>
        {requestedFocus && !focusAvailable ? (
          <p className="rounded-xl border border-amber-200 bg-amber-50 p-4 text-sm font-semibold text-amber-900">
            The focused payment item is no longer available in this workspace.
          </p>
        ) : null}
        <section className="rounded-2xl border border-slate-200 bg-white p-6 shadow-sm" aria-labelledby="payments-overview">
          <h2 id="payments-overview" className="text-lg font-bold text-slate-900">Financial management overview</h2>
          <p className="mt-2 text-sm leading-6 text-slate-600">
            This workspace shows placement payment requirements, receipt recording,
            receipt clearance, allocations, reversals, and waivers in a controlled financial timeline.
          </p>
          <SummaryGrid summary={page.summary} />
        </section>

        <section className="rounded-2xl border border-slate-200 bg-white p-6 shadow-sm" aria-labelledby="placement-financial-status">
          <h2 id="placement-financial-status" className="text-lg font-bold text-slate-900">Placement payment status</h2>
          {page.emptyState.placements ? (
            <p className="mt-3 text-sm text-slate-600">
              No active or historically evidenced placements are available for financial management.
            </p>
          ) : (
            <ul className="mt-4 space-y-3" aria-label="Placement payment records">
              {page.placements.map((row) => {
                const managementLabel = managementStateLabels[row.managementState];
                const managementDescription = managementStateDescriptions[row.managementState];
                const isHistorical = historicalPlacementStatuses.has(row.placementStatus);

                return (
                  <li
                    key={row.placementId}
                    className={focusAvailable && row.placementId === focusedPlacement
                      ? "rounded-xl border border-amber-400 bg-amber-50/40 p-4 ring-2 ring-amber-200"
                      : "rounded-xl border border-slate-200 p-4"}
                  >
                    <article>
                      {focusAvailable && row.placementId === focusedPlacement ? (
                        <p className="mb-3 text-xs font-bold uppercase tracking-[0.14em] text-amber-800">
                          Opened from Command Center
                        </p>
                      ) : null}
                      <h3 className="text-base font-semibold text-slate-900">
                        {row.advertiserName} · {row.campaignName} · Slot {row.slotIdentifier}
                      </h3>
                      <p className="mt-1 text-sm text-slate-600">
                        Placement status: <span className="font-semibold text-slate-900">{row.placementStatus}</span>
                        {isHistorical ? " (historical financial evidence)" : ""}
                      </p>

                      {row.evidenceConflictDetected && (
                        <p className="mt-3 rounded-lg border border-red-300 bg-red-50 px-3 py-2 text-sm font-semibold text-red-800" role="status">
                          Evidence conflict: financial evidence requires administrative review.
                        </p>
                      )}

                      <dl className="mt-4 grid gap-3 text-sm text-slate-700 sm:grid-cols-2 lg:grid-cols-4">
                        <div>
                          <dt className="font-semibold text-slate-900">Sale price</dt>
                          <dd>{row.salePrice.formatted}</dd>
                        </div>
                        <div>
                          <dt className="font-semibold text-slate-900">Required amount</dt>
                          <dd>{row.requirement.formattedRequiredAmount ?? "Not set"}</dd>
                        </div>
                        <div>
                          <dt className="font-semibold text-slate-900">Gross allocated</dt>
                          <dd>{row.totals.formattedGrossAllocated}</dd>
                        </div>
                        <div>
                          <dt className="font-semibold text-slate-900">Cleared allocated</dt>
                          <dd>{row.totals.formattedClearedAllocated}</dd>
                        </div>
                        <div>
                          <dt className="font-semibold text-slate-900">Reversals</dt>
                          <dd>{row.totals.formattedReversed}</dd>
                        </div>
                        <div>
                          <dt className="font-semibold text-slate-900">Net cleared</dt>
                          <dd>{row.totals.formattedNetCleared}</dd>
                        </div>
                        <div className="sm:col-span-2 lg:col-span-2">
                          <dt className="font-semibold text-slate-900">Financial management state</dt>
                          <dd>
                            <span className="font-semibold text-slate-900">{managementLabel}</span>
                            <span className="ml-2 text-slate-600">{managementDescription}</span>
                          </dd>
                        </div>
                      </dl>
                      {canRenderRequirementControl(row) && (
                        <EnsurePaymentRequirementForm
                          placementId={row.placementId}
                          advertiserName={row.advertiserName}
                          campaignName={row.campaignName}
                          slotIdentifier={row.slotIdentifier}
                          formattedSalePrice={row.salePrice.formatted}
                        />
                      )}
                      {canRenderWaiverControl(page.canWaivePaymentRequirements, row) && (
                        <WaivePaymentRequirementForm
                          placementId={row.placementId}
                          advertiserName={row.advertiserName}
                          campaignName={row.campaignName}
                          slotIdentifier={row.slotIdentifier}
                          formattedRequiredAmount={row.requirement.formattedRequiredAmount as string}
                          formattedNetClearedAmount={row.totals.formattedNetCleared}
                        />
                      )}
                      {page.canConfirmSales
                        && row.placementStatus === "reserved"
                        && row.requirementSatisfied
                        && !row.evidenceConflictDetected
                        && isCanonicalUuid(row.placementId) && (
                        <ConfirmSaleForm
                          placementId={row.placementId}
                          advertiserName={row.advertiserName}
                          slotIdentifier={row.slotIdentifier}
                        />
                      )}
                    </article>
                  </li>
                );
              })}
            </ul>
          )}
        </section>

        <section className="rounded-2xl border border-slate-200 bg-white p-6 shadow-sm" aria-labelledby="receipt-summaries">
          <h2 id="receipt-summaries" className="text-lg font-bold text-slate-900">Receipt summaries</h2>
          <div className="mt-4">
            <RecordPaymentReceiptForm advertiserOptions={page.advertiserOptions} />
          </div>
          {page.emptyState.receipts ? (
            <p className="mt-3 text-sm text-slate-600">
              No payment receipts have been recorded.
              {advertiserOptionCount > 0
                ? ` ${advertiserOptionCount} advertiser option${advertiserOptionCount === 1 ? " is" : "s are"} available for future receipt recording.`
                : ""}
            </p>
          ) : (
            <ul className="mt-4 space-y-3" aria-label="Payment receipt summaries">
              {page.receipts.map((row) => {
                const placementOptions = buildAllocationPlacementOptions(row, page.placements);
                return (
                  <li
                    key={row.receiptId}
                    className={focusAvailable && focusedReceiptIds.has(row.receiptId)
                      ? "rounded-xl border border-amber-400 bg-amber-50/40 p-4 ring-2 ring-amber-200"
                      : "rounded-xl border border-slate-200 p-4"}
                  >
                    <article>
                      {focusAvailable && focusedReceiptIds.has(row.receiptId) ? (
                        <p className="mb-3 text-xs font-bold uppercase tracking-[0.14em] text-amber-800">
                          Resolution candidate from Command Center
                        </p>
                      ) : null}
                      <h3 className="text-base font-semibold text-slate-900">{row.advertiserName}</h3>
                      <dl className="mt-3 grid gap-3 text-sm text-slate-700 sm:grid-cols-2 lg:grid-cols-4">
                        <div>
                          <dt className="font-semibold text-slate-900">Gross amount</dt>
                          <dd>{row.grossAmount.formatted}</dd>
                        </div>
                        <div>
                          <dt className="font-semibold text-slate-900">Payment method</dt>
                          <dd>{paymentMethodLabels[row.paymentMethod]}</dd>
                        </div>
                        <div>
                          <dt className="font-semibold text-slate-900">Received</dt>
                          <dd>{row.receivedAtDisplay}</dd>
                        </div>
                        <div>
                          <dt className="font-semibold text-slate-900">Clearance state</dt>
                          <dd>{row.cleared ? "Cleared" : "Not cleared"}</dd>
                        </div>
                        <div>
                          <dt className="font-semibold text-slate-900">Cleared at</dt>
                          <dd>{row.clearedAtDisplay ?? "Not cleared"}</dd>
                        </div>
                        <div>
                          <dt className="font-semibold text-slate-900">Allocated amount</dt>
                          <dd>{row.totalAllocated.formatted}</dd>
                        </div>
                        <div>
                          <dt className="font-semibold text-slate-900">Remaining allocatable</dt>
                          <dd>{row.remainingAllocatable.formatted}</dd>
                        </div>
                        <div>
                          <dt className="font-semibold text-slate-900">Allocation count</dt>
                          <dd>{row.allocationCount}</dd>
                        </div>
                        <div className="sm:col-span-2 lg:col-span-4">
                          <dt className="font-semibold text-slate-900">Allocation state</dt>
                          <dd>{receiptAllocationStateLabels[row.allocationState]}</dd>
                        </div>
                      </dl>
                      {canRenderAllocationControl(row, placementOptions) && (
                        <AllocatePaymentReceiptForm
                          receiptId={row.receiptId}
                          advertiserName={row.advertiserName}
                          formattedRemainingAllocatable={row.remainingAllocatable.formatted}
                          receiptCleared={row.cleared}
                          placementOptions={placementOptions}
                          initialPlacementId={focusAvailable
                            && focusedReceiptIds.has(row.receiptId)
                            && resolvedFocus?.actionCode === "financial_receipt_allocate"
                            ? focusedPlacement
                            : undefined}
                        />
                      )}
                      {shouldShowNoEligiblePlacementMessage(row, placementOptions) && (
                        <p className="mt-4 rounded-lg border border-slate-200 bg-slate-50 px-3 py-2 text-sm text-slate-700">
                          No eligible same-advertiser payment requirements are currently available for allocation.
                        </p>
                      )}
                      {canRenderClearanceControl(row) && (
                        <ClearPaymentReceiptForm
                          receiptId={row.receiptId}
                          advertiserName={row.advertiserName}
                          formattedGrossAmount={row.grossAmount.formatted}
                          receivedAtDisplay={row.receivedAtDisplay}
                        />
                      )}
                    </article>
                  </li>
                );
              })}
            </ul>
          )}
        </section>

        <section className="rounded-2xl border border-slate-200 bg-white p-6 shadow-sm" aria-labelledby="allocation-summaries">
          <h2 id="allocation-summaries" className="text-lg font-bold text-slate-900">Allocation summaries</h2>
          {page.emptyState.allocations ? (
            <p className="mt-3 text-sm text-slate-600">
              No receipt funds have been allocated to placement requirements.
            </p>
          ) : (
            <ul className="mt-4 space-y-3" aria-label="Payment allocation summaries">
              {page.allocations.map((row) => (
                <li key={row.paymentAllocationId} className="rounded-xl border border-slate-200 p-4">
                  <article>
                    <h3 className="text-base font-semibold text-slate-900">
                      {row.advertiserName} · {row.campaignName} · Slot {row.slotIdentifier}
                    </h3>
                    <dl className="mt-3 grid gap-3 text-sm text-slate-700 sm:grid-cols-2 lg:grid-cols-4">
                      <div>
                        <dt className="font-semibold text-slate-900">Allocated amount</dt>
                        <dd>{row.allocatedAmount.formatted}</dd>
                      </div>
                      <div>
                        <dt className="font-semibold text-slate-900">Receipt clearance state</dt>
                        <dd>{row.receiptCleared ? "Cleared" : "Not cleared"}</dd>
                      </div>
                      <div>
                        <dt className="font-semibold text-slate-900">Cleared at</dt>
                        <dd>{row.clearedAtDisplay ?? "Not cleared"}</dd>
                      </div>
                      <div>
                        <dt className="font-semibold text-slate-900">Allocation recorded</dt>
                        <dd>{row.allocationCreatedAtDisplay}</dd>
                      </div>
                      <div>
                        <dt className="font-semibold text-slate-900">Reversed amount</dt>
                        <dd>{row.reversedAmount.formatted}</dd>
                      </div>
                      <div>
                        <dt className="font-semibold text-slate-900">Remaining reversible</dt>
                        <dd>{row.remainingReversibleAmount.formatted}</dd>
                      </div>
                      <div>
                        <dt className="font-semibold text-slate-900">Reversal count</dt>
                        <dd>{row.reversalCount}</dd>
                      </div>
                      <div className="sm:col-span-2 lg:col-span-4">
                        <dt className="font-semibold text-slate-900">Reversal state</dt>
                        <dd>{reversalStateLabels[row.reversalState]}</dd>
                      </div>
                    </dl>
                    {canRenderAllocationReversalControl(row) && (
                      <RecordPaymentAllocationReversalForm
                        paymentAllocationId={row.paymentAllocationId}
                        advertiserName={row.advertiserName}
                        campaignName={row.campaignName}
                        slotIdentifier={row.slotIdentifier}
                        formattedAllocatedAmount={row.allocatedAmount.formatted}
                        formattedReversedAmount={row.reversedAmount.formatted}
                        formattedRemainingReversibleAmount={row.remainingReversibleAmount.formatted}
                      />
                    )}
                  </article>
                </li>
              ))}
            </ul>
          )}
        </section>
      </PageContainer>
    </>
  );
}

function SummaryGrid({ summary }: { summary: FinancialManagementSummary }) {
  const cards: Array<{ label: string; value: number; emphasize?: boolean }> = [
    { label: "Placement count", value: summary.placementCount },
    { label: "Missing requirement count", value: summary.requirementMissingCount },
    { label: "Satisfied count", value: summary.satisfiedCount },
    { label: "Waiver count", value: summary.waiverCount },
    {
      label: "Evidence conflict count",
      value: summary.evidenceConflictCount,
      emphasize: summary.evidenceConflictCount > 0,
    },
    { label: "Receipt count", value: summary.receiptCount },
    { label: "Uncleared receipt count", value: summary.unclearedReceiptCount },
    { label: "Allocatable receipt count", value: summary.allocatableReceiptCount },
    { label: "Allocation count", value: summary.allocationCount },
    { label: "Reversible allocation count", value: summary.reversibleAllocationCount },
  ];

  return (
    <dl className="mt-4 grid gap-3 sm:grid-cols-2 xl:grid-cols-5" aria-label="Financial summary counts">
      {cards.map((card) => (
        <div
          key={card.label}
          className={card.emphasize
            ? "rounded-xl border border-red-300 bg-red-50 p-3"
            : "rounded-xl border border-slate-200 bg-slate-50 p-3"}
        >
          <dt className={card.emphasize ? "text-xs font-bold uppercase tracking-wide text-red-700" : "text-xs font-bold uppercase tracking-wide text-slate-600"}>
            {card.label}
          </dt>
          <dd className={card.emphasize ? "mt-2 text-2xl font-black text-red-800" : "mt-2 text-2xl font-black text-slate-900"}>
            {card.value}
          </dd>
        </div>
      ))}
    </dl>
  );
}

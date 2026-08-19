import "server-only";

import { redirect } from "next/navigation";

import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError, requireQueryArrayData } from "@/lib/query";
import { canViewCampaignFinancials } from "@/lib/security";
import {
  campaignStatuses,
  hasExactOwnDataKeys,
  isCanonicalCurrencyCode,
  isCanonicalIsoTimestamp,
  isCanonicalNonNegativeBigintString,
  isCanonicalPositiveBigintString,
  isCanonicalUuid,
  paymentMethods,
  placementStatuses,
} from "@/lib/validation";

export type PaymentMethod = (typeof paymentMethods)[number];
export type CampaignStatus = (typeof campaignStatuses)[number];
export type PlacementStatus = (typeof placementStatuses)[number];

export type MoneyDisplay = {
  cents: string;
  currency: string;
  formatted: string;
};

export type PlacementManagementState =
  | "evidence_conflict"
  | "requirement_missing"
  | "waived"
  | "satisfied"
  | "partially_satisfied"
  | "allocated_uncleared"
  | "unpaid";

export type ReceiptAllocationState =
  | "unallocated"
  | "partially_allocated"
  | "fully_allocated";

export type ReversalState =
  | "none"
  | "partially_reversed"
  | "fully_reversed";

export interface PlacementFinancialStatusRow {
  placement_id: string;
  advertiser_id: string;
  advertiser_name: string;
  campaign_id: string;
  campaign_name: string;
  campaign_status: CampaignStatus;
  campaign_slot_id: string;
  slot_identifier: string;
  placement_status: PlacementStatus;
  sale_price_cents: string;
  currency: string;
  payment_requirement_id: string | null;
  requirement_present: boolean;
  required_amount_cents: string | null;
  gross_allocated_amount_cents: string;
  cleared_allocated_amount_cents: string;
  reversed_amount_cents: string;
  net_cleared_allocated_amount_cents: string;
  full_waiver_present: boolean;
  requirement_satisfied: boolean;
  evidence_conflict_detected: boolean;
}

export interface PaymentReceiptSummaryRow {
  receipt_id: string;
  advertiser_id: string;
  advertiser_name: string;
  gross_amount_cents: string;
  currency: string;
  payment_method: PaymentMethod;
  received_at: string;
  cleared: boolean;
  cleared_at: string | null;
  total_allocated_amount_cents: string;
  remaining_allocatable_amount_cents: string;
  allocation_count: string;
}

export interface PaymentAllocationSummaryRow {
  payment_allocation_id: string;
  receipt_id: string;
  placement_id: string;
  payment_requirement_id: string;
  advertiser_id: string;
  advertiser_name: string;
  campaign_id: string;
  campaign_name: string;
  campaign_slot_id: string;
  slot_identifier: string;
  allocated_amount_cents: string;
  currency: string;
  receipt_cleared: boolean;
  cleared_at: string | null;
  reversed_amount_cents: string;
  remaining_reversible_amount_cents: string;
  reversal_count: string;
  allocation_created_at: string;
}

export interface PaymentAdvertiserOptionRow {
  advertiser_id: string;
  advertiser_name: string;
}

export interface PlacementManagementRequirementDisplay {
  present: boolean;
  paymentRequirementId: string | null;
  requiredCents: string | null;
  formattedRequiredAmount: string | null;
}

export interface PlacementManagementTotalsDisplay {
  grossAllocatedCents: string;
  formattedGrossAllocated: string;
  clearedAllocatedCents: string;
  formattedClearedAllocated: string;
  reversedCents: string;
  formattedReversed: string;
  netClearedCents: string;
  formattedNetCleared: string;
}

export interface PlacementFinancialStatusViewModel {
  placementId: string;
  advertiserId: string;
  advertiserName: string;
  campaignId: string;
  campaignName: string;
  campaignStatus: CampaignStatus;
  campaignSlotId: string;
  slotIdentifier: string;
  placementStatus: PlacementStatus;
  salePrice: MoneyDisplay;
  requirement: PlacementManagementRequirementDisplay;
  totals: PlacementManagementTotalsDisplay;
  fullWaiverPresent: boolean;
  requirementSatisfied: boolean;
  evidenceConflictDetected: boolean;
  managementState: PlacementManagementState;
}

export interface ReceiptViewModel {
  receiptId: string;
  advertiserId: string;
  advertiserName: string;
  grossAmount: MoneyDisplay;
  paymentMethod: PaymentMethod;
  receivedAt: string;
  receivedAtDisplay: string;
  cleared: boolean;
  clearedAt: string | null;
  clearedAtDisplay: string | null;
  totalAllocated: MoneyDisplay;
  remainingAllocatable: MoneyDisplay;
  allocationCount: number;
  allocationState: ReceiptAllocationState;
}

export interface AllocationViewModel {
  paymentAllocationId: string;
  receiptId: string;
  placementId: string;
  paymentRequirementId: string;
  advertiserId: string;
  advertiserName: string;
  campaignId: string;
  campaignName: string;
  campaignSlotId: string;
  slotIdentifier: string;
  allocatedAmount: MoneyDisplay;
  receiptCleared: boolean;
  clearedAt: string | null;
  clearedAtDisplay: string | null;
  reversedAmount: MoneyDisplay;
  remainingReversibleAmount: MoneyDisplay;
  reversalCount: number;
  allocationCreatedAt: string;
  allocationCreatedAtDisplay: string;
  reversalState: ReversalState;
}

export interface AdvertiserOptionViewModel {
  advertiserId: string;
  advertiserName: string;
}

export interface FinancialManagementSummary {
  placementCount: number;
  requirementMissingCount: number;
  satisfiedCount: number;
  waiverCount: number;
  evidenceConflictCount: number;
  receiptCount: number;
  unclearedReceiptCount: number;
  allocatableReceiptCount: number;
  allocationCount: number;
  reversibleAllocationCount: number;
}

export interface FinancialManagementEmptyState {
  placements: boolean;
  receipts: boolean;
  allocations: boolean;
  advertiserOptions: boolean;
  hasAnyData: boolean;
}

export interface FinancialManagementPageData {
  canWaivePaymentRequirements: boolean;
  canConfirmSales: boolean;
  placements: PlacementFinancialStatusViewModel[];
  receipts: ReceiptViewModel[];
  allocations: AllocationViewModel[];
  advertiserOptions: AdvertiserOptionViewModel[];
  summary: FinancialManagementSummary;
  emptyState: FinancialManagementEmptyState;
}

export type PaymentNavigationActionCode =
  | "financial_requirement_create"
  | "financial_receipt_clear"
  | "financial_receipt_allocate"
  | "financial_resolve";

export interface PaymentNavigationFocus {
  actionCode: PaymentNavigationActionCode;
  placementId: string;
  receiptIds: string[];
}

const PLACEMENT_FINANCIAL_KEYS = [
  "placement_id",
  "advertiser_id",
  "advertiser_name",
  "campaign_id",
  "campaign_name",
  "campaign_status",
  "campaign_slot_id",
  "slot_identifier",
  "placement_status",
  "sale_price_cents",
  "currency",
  "payment_requirement_id",
  "requirement_present",
  "required_amount_cents",
  "gross_allocated_amount_cents",
  "cleared_allocated_amount_cents",
  "reversed_amount_cents",
  "net_cleared_allocated_amount_cents",
  "full_waiver_present",
  "requirement_satisfied",
  "evidence_conflict_detected",
] as const;

const RECEIPT_SUMMARY_KEYS = [
  "receipt_id",
  "advertiser_id",
  "advertiser_name",
  "gross_amount_cents",
  "currency",
  "payment_method",
  "received_at",
  "cleared",
  "cleared_at",
  "total_allocated_amount_cents",
  "remaining_allocatable_amount_cents",
  "allocation_count",
] as const;

const ALLOCATION_SUMMARY_KEYS = [
  "payment_allocation_id",
  "receipt_id",
  "placement_id",
  "payment_requirement_id",
  "advertiser_id",
  "advertiser_name",
  "campaign_id",
  "campaign_name",
  "campaign_slot_id",
  "slot_identifier",
  "allocated_amount_cents",
  "currency",
  "receipt_cleared",
  "cleared_at",
  "reversed_amount_cents",
  "remaining_reversible_amount_cents",
  "reversal_count",
  "allocation_created_at",
] as const;

const ADVERTISER_OPTION_KEYS = ["advertiser_id", "advertiser_name"] as const;
const PAYMENT_NAVIGATION_KEYS = ["action_code", "placement_id", "receipt_id"] as const;
const PAYMENT_NAVIGATION_ACTIONS = new Set<PaymentNavigationActionCode>([
  "financial_requirement_create",
  "financial_receipt_clear",
  "financial_receipt_allocate",
  "financial_resolve",
]);
const COMMAND_CENTER_NAVIGATION_KEY = /^ccn1_[0-9a-f]{64}$/;

const PAYMENT_METHOD_SET = new Set<PaymentMethod>(paymentMethods);
const PLACEMENT_STATUS_SET = new Set<PlacementStatus>(placementStatuses);
const CAMPAIGN_STATUS_SET = new Set<CampaignStatus>(campaignStatuses);
const UTC_DATE_TIME_FORMATTER = new Intl.DateTimeFormat("en-US", {
  dateStyle: "medium",
  timeStyle: "short",
  timeZone: "UTC",
});

function toBigInt(value: string): bigint {
  return BigInt(value);
}

function compareBigIntStrings(left: string, right: string): number {
  const leftValue = toBigInt(left);
  const rightValue = toBigInt(right);
  if (leftValue < rightValue) return -1;
  if (leftValue > rightValue) return 1;
  return 0;
}

function subtractBigIntStrings(left: string, right: string): string {
  return (toBigInt(left) - toBigInt(right)).toString();
}

function formatGroupedInteger(value: string): string {
  return value.replace(/\B(?=(\d{3})+(?!\d))/g, ",");
}

export function formatMoneyDisplay(cents: string, currency: string): string {
  const whole = cents.length > 2 ? cents.slice(0, -2) : "0";
  const fractional = cents.slice(-2).padStart(2, "0");
  return `${currency} ${formatGroupedInteger(whole)}.${fractional}`;
}

export function formatUtcDateTimeDisplay(value: string | null): string | null {
  if (value === null) {
    return null;
  }

  return UTC_DATE_TIME_FORMATTER.format(new Date(value));
}

function moneyDisplay(cents: string, currency: string): MoneyDisplay {
  return {
    cents,
    currency,
    formatted: formatMoneyDisplay(cents, currency),
  };
}

function countToNumber(value: string, operation: string): number {
  if (!/^(0|[1-9][0-9]*)$/.test(value)) {
    throw new ApplicationQueryError(operation);
  }

  const numeric = Number(value);
  if (!Number.isSafeInteger(numeric) || numeric < 0 || numeric > 2000) {
    throw new ApplicationQueryError(operation);
  }

  return numeric;
}

function isPaymentMethod(value: unknown): value is PaymentMethod {
  return typeof value === "string" && PAYMENT_METHOD_SET.has(value as PaymentMethod);
}

function isPlacementStatus(value: unknown): value is PlacementStatus {
  return typeof value === "string" && PLACEMENT_STATUS_SET.has(value as PlacementStatus);
}

function isCampaignStatus(value: unknown): value is CampaignStatus {
  return typeof value === "string" && CAMPAIGN_STATUS_SET.has(value as CampaignStatus);
}

export function isPlacementFinancialStatusRow(value: unknown): value is PlacementFinancialStatusRow {
  if (!hasExactOwnDataKeys(value, PLACEMENT_FINANCIAL_KEYS)) {
    return false;
  }

  const row = value as unknown as PlacementFinancialStatusRow;
  if (
    !isCanonicalUuid(row.placement_id)
    || !isCanonicalUuid(row.advertiser_id)
    || typeof row.advertiser_name !== "string"
    || row.advertiser_name.trim().length === 0
    || !isCanonicalUuid(row.campaign_id)
    || typeof row.campaign_name !== "string"
    || row.campaign_name.trim().length === 0
    || !isCampaignStatus(row.campaign_status)
    || !isCanonicalUuid(row.campaign_slot_id)
    || typeof row.slot_identifier !== "string"
    || row.slot_identifier.trim().length === 0
    || !isPlacementStatus(row.placement_status)
    || !isCanonicalPositiveBigintString(row.sale_price_cents)
    || !isCanonicalCurrencyCode(row.currency)
    || typeof row.requirement_present !== "boolean"
    || typeof row.full_waiver_present !== "boolean"
    || typeof row.requirement_satisfied !== "boolean"
    || typeof row.evidence_conflict_detected !== "boolean"
  ) {
    return false;
  }

  const totals = [
    row.gross_allocated_amount_cents,
    row.cleared_allocated_amount_cents,
    row.reversed_amount_cents,
    row.net_cleared_allocated_amount_cents,
  ];

  if (!totals.every(isCanonicalNonNegativeBigintString)) {
    return false;
  }

  if (row.requirement_present) {
    if (
      !isCanonicalUuid(row.payment_requirement_id)
      || !isCanonicalPositiveBigintString(row.required_amount_cents)
      || compareBigIntStrings(row.gross_allocated_amount_cents, row.cleared_allocated_amount_cents) < 0
      || compareBigIntStrings(row.cleared_allocated_amount_cents, row.reversed_amount_cents) < 0
      || compareBigIntStrings(row.reversed_amount_cents, row.cleared_allocated_amount_cents) > 0
      || subtractBigIntStrings(row.cleared_allocated_amount_cents, row.reversed_amount_cents) !== row.net_cleared_allocated_amount_cents
      || (row.full_waiver_present && !row.requirement_satisfied)
      || (row.evidence_conflict_detected && row.requirement_satisfied)
    ) {
      return false;
    }
  } else {
    if (
      row.payment_requirement_id !== null
      || row.required_amount_cents !== null
      || row.full_waiver_present
      || row.requirement_satisfied
      || row.gross_allocated_amount_cents !== "0"
      || row.cleared_allocated_amount_cents !== "0"
      || row.reversed_amount_cents !== "0"
      || row.net_cleared_allocated_amount_cents !== "0"
    ) {
      return false;
    }
  }

  return true;
}

export function isPaymentReceiptSummaryRow(value: unknown): value is PaymentReceiptSummaryRow {
  if (!hasExactOwnDataKeys(value, RECEIPT_SUMMARY_KEYS)) {
    return false;
  }

  const row = value as unknown as PaymentReceiptSummaryRow;
  if (
    !isCanonicalUuid(row.receipt_id)
    || !isCanonicalUuid(row.advertiser_id)
    || typeof row.advertiser_name !== "string"
    || row.advertiser_name.trim().length === 0
    || !isCanonicalPositiveBigintString(row.gross_amount_cents)
    || !isCanonicalCurrencyCode(row.currency)
    || !isPaymentMethod(row.payment_method)
    || !isCanonicalIsoTimestamp(row.received_at)
    || typeof row.cleared !== "boolean"
    || !isCanonicalNonNegativeBigintString(row.total_allocated_amount_cents)
    || !isCanonicalNonNegativeBigintString(row.remaining_allocatable_amount_cents)
    || !isCanonicalNonNegativeBigintString(row.allocation_count)
  ) {
    return false;
  }

  if (row.cleared ? row.cleared_at === null : row.cleared_at !== null) {
    return false;
  }

  if (row.cleared_at !== null && !isCanonicalIsoTimestamp(row.cleared_at)) {
    return false;
  }

  if (
    compareBigIntStrings(row.total_allocated_amount_cents, row.gross_amount_cents) > 0
    || subtractBigIntStrings(row.gross_amount_cents, row.total_allocated_amount_cents) !== row.remaining_allocatable_amount_cents
  ) {
    return false;
  }

  return true;
}

export function isPaymentAllocationSummaryRow(value: unknown): value is PaymentAllocationSummaryRow {
  if (!hasExactOwnDataKeys(value, ALLOCATION_SUMMARY_KEYS)) {
    return false;
  }

  const row = value as unknown as PaymentAllocationSummaryRow;
  if (
    !isCanonicalUuid(row.payment_allocation_id)
    || !isCanonicalUuid(row.receipt_id)
    || !isCanonicalUuid(row.placement_id)
    || !isCanonicalUuid(row.payment_requirement_id)
    || !isCanonicalUuid(row.advertiser_id)
    || typeof row.advertiser_name !== "string"
    || row.advertiser_name.trim().length === 0
    || !isCanonicalUuid(row.campaign_id)
    || typeof row.campaign_name !== "string"
    || row.campaign_name.trim().length === 0
    || !isCanonicalUuid(row.campaign_slot_id)
    || typeof row.slot_identifier !== "string"
    || row.slot_identifier.trim().length === 0
    || !isCanonicalPositiveBigintString(row.allocated_amount_cents)
    || !isCanonicalCurrencyCode(row.currency)
    || typeof row.receipt_cleared !== "boolean"
    || !isCanonicalNonNegativeBigintString(row.reversed_amount_cents)
    || !isCanonicalNonNegativeBigintString(row.remaining_reversible_amount_cents)
    || !isCanonicalNonNegativeBigintString(row.reversal_count)
    || !isCanonicalIsoTimestamp(row.allocation_created_at)
  ) {
    return false;
  }

  if (row.receipt_cleared ? row.cleared_at === null : row.cleared_at !== null) {
    return false;
  }

  if (row.cleared_at !== null && !isCanonicalIsoTimestamp(row.cleared_at)) {
    return false;
  }

  if (
    compareBigIntStrings(row.reversed_amount_cents, row.allocated_amount_cents) > 0
    || subtractBigIntStrings(row.allocated_amount_cents, row.reversed_amount_cents) !== row.remaining_reversible_amount_cents
  ) {
    return false;
  }

  return true;
}

export function isPaymentAdvertiserOptionRow(value: unknown): value is PaymentAdvertiserOptionRow {
  if (!hasExactOwnDataKeys(value, ADVERTISER_OPTION_KEYS)) {
    return false;
  }

  const row = value as unknown as PaymentAdvertiserOptionRow;
  return isCanonicalUuid(row.advertiser_id)
    && typeof row.advertiser_name === "string"
    && row.advertiser_name.trim().length > 0;
}

function validateRows<T>(
  operation: string,
  rows: unknown[],
  isRow: (value: unknown) => value is T,
  getId: (row: T) => string,
): T[] {
  const validated: T[] = [];
  const ids = new Set<string>();

  for (const row of rows) {
    if (!isRow(row)) {
      throw new ApplicationQueryError(operation);
    }

    const id = getId(row);
    if (ids.has(id)) {
      throw new ApplicationQueryError(operation);
    }

    ids.add(id);
    validated.push(row);
  }

  return validated;
}

function buildMoney(cents: string, currency: string): MoneyDisplay {
  return moneyDisplay(cents, currency);
}

function buildPlacementManagementState(row: PlacementFinancialStatusRow): PlacementManagementState {
  if (row.evidence_conflict_detected) return "evidence_conflict";
  if (!row.requirement_present) return "requirement_missing";
  if (row.full_waiver_present) return "waived";
  if (row.requirement_satisfied) return "satisfied";
  if (row.net_cleared_allocated_amount_cents !== "0") return "partially_satisfied";
  if (row.gross_allocated_amount_cents !== "0") return "allocated_uncleared";
  return "unpaid";
}

export function buildPlacementFinancialStatusViewModel(row: PlacementFinancialStatusRow): PlacementFinancialStatusViewModel {
  return {
    placementId: row.placement_id,
    advertiserId: row.advertiser_id,
    advertiserName: row.advertiser_name,
    campaignId: row.campaign_id,
    campaignName: row.campaign_name,
    campaignStatus: row.campaign_status,
    campaignSlotId: row.campaign_slot_id,
    slotIdentifier: row.slot_identifier,
    placementStatus: row.placement_status,
    salePrice: buildMoney(row.sale_price_cents, row.currency),
    requirement: {
      present: row.requirement_present,
      paymentRequirementId: row.payment_requirement_id,
      requiredCents: row.required_amount_cents,
      formattedRequiredAmount: row.required_amount_cents === null ? null : formatMoneyDisplay(row.required_amount_cents, row.currency),
    },
    totals: {
      grossAllocatedCents: row.gross_allocated_amount_cents,
      formattedGrossAllocated: formatMoneyDisplay(row.gross_allocated_amount_cents, row.currency),
      clearedAllocatedCents: row.cleared_allocated_amount_cents,
      formattedClearedAllocated: formatMoneyDisplay(row.cleared_allocated_amount_cents, row.currency),
      reversedCents: row.reversed_amount_cents,
      formattedReversed: formatMoneyDisplay(row.reversed_amount_cents, row.currency),
      netClearedCents: row.net_cleared_allocated_amount_cents,
      formattedNetCleared: formatMoneyDisplay(row.net_cleared_allocated_amount_cents, row.currency),
    },
    fullWaiverPresent: row.full_waiver_present,
    requirementSatisfied: row.requirement_satisfied,
    evidenceConflictDetected: row.evidence_conflict_detected,
    managementState: buildPlacementManagementState(row),
  };
}

function buildReceiptAllocationState(row: PaymentReceiptSummaryRow): ReceiptAllocationState {
  if (row.total_allocated_amount_cents === "0") return "unallocated";
  if (row.total_allocated_amount_cents === row.gross_amount_cents) return "fully_allocated";
  return "partially_allocated";
}

export function buildReceiptViewModel(row: PaymentReceiptSummaryRow): ReceiptViewModel {
  return {
    receiptId: row.receipt_id,
    advertiserId: row.advertiser_id,
    advertiserName: row.advertiser_name,
    grossAmount: buildMoney(row.gross_amount_cents, row.currency),
    paymentMethod: row.payment_method,
    receivedAt: row.received_at,
    receivedAtDisplay: formatUtcDateTimeDisplay(row.received_at) ?? "Not available",
    cleared: row.cleared,
    clearedAt: row.cleared_at,
    clearedAtDisplay: formatUtcDateTimeDisplay(row.cleared_at),
    totalAllocated: buildMoney(row.total_allocated_amount_cents, row.currency),
    remainingAllocatable: buildMoney(row.remaining_allocatable_amount_cents, row.currency),
    allocationCount: countToNumber(row.allocation_count, "financial receipt summary"),
    allocationState: buildReceiptAllocationState(row),
  };
}

function buildReversalState(row: PaymentAllocationSummaryRow): ReversalState {
  if (row.reversed_amount_cents === "0") return "none";
  if (row.reversed_amount_cents === row.allocated_amount_cents) return "fully_reversed";
  return "partially_reversed";
}

export function buildAllocationViewModel(row: PaymentAllocationSummaryRow): AllocationViewModel {
  return {
    paymentAllocationId: row.payment_allocation_id,
    receiptId: row.receipt_id,
    placementId: row.placement_id,
    paymentRequirementId: row.payment_requirement_id,
    advertiserId: row.advertiser_id,
    advertiserName: row.advertiser_name,
    campaignId: row.campaign_id,
    campaignName: row.campaign_name,
    campaignSlotId: row.campaign_slot_id,
    slotIdentifier: row.slot_identifier,
    allocatedAmount: buildMoney(row.allocated_amount_cents, row.currency),
    receiptCleared: row.receipt_cleared,
    clearedAt: row.cleared_at,
    clearedAtDisplay: formatUtcDateTimeDisplay(row.cleared_at),
    reversedAmount: buildMoney(row.reversed_amount_cents, row.currency),
    remainingReversibleAmount: buildMoney(row.remaining_reversible_amount_cents, row.currency),
    reversalCount: countToNumber(row.reversal_count, "financial allocation summary"),
    allocationCreatedAt: row.allocation_created_at,
    allocationCreatedAtDisplay: formatUtcDateTimeDisplay(row.allocation_created_at) ?? "Not available",
    reversalState: buildReversalState(row),
  };
}

function buildAdvertiserOptionViewModel(row: PaymentAdvertiserOptionRow): AdvertiserOptionViewModel {
  return {
    advertiserId: row.advertiser_id,
    advertiserName: row.advertiser_name,
  };
}

function buildFinancialManagementSummary(
  placements: PlacementFinancialStatusViewModel[],
  receipts: ReceiptViewModel[],
  allocations: AllocationViewModel[],
): FinancialManagementSummary {
  return {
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
  };
}

function buildEmptyState(
  placements: PlacementFinancialStatusViewModel[],
  receipts: ReceiptViewModel[],
  allocations: AllocationViewModel[],
  advertiserOptions: AdvertiserOptionViewModel[],
): FinancialManagementEmptyState {
  return {
    placements: placements.length === 0,
    receipts: receipts.length === 0,
    allocations: allocations.length === 0,
    advertiserOptions: advertiserOptions.length === 0,
    hasAnyData: placements.length > 0 || receipts.length > 0 || allocations.length > 0 || advertiserOptions.length > 0,
  };
}

export function buildFinancialManagementPageData(input: {
  placements: PlacementFinancialStatusRow[];
  receipts: PaymentReceiptSummaryRow[];
  allocations: PaymentAllocationSummaryRow[];
  advertiserOptions: PaymentAdvertiserOptionRow[];
}): FinancialManagementPageData {
  const placements = input.placements.map(buildPlacementFinancialStatusViewModel);
  const receipts = input.receipts.map(buildReceiptViewModel);
  const allocations = input.allocations.map(buildAllocationViewModel);
  const advertiserOptions = input.advertiserOptions.map(buildAdvertiserOptionViewModel);

  return {
    canWaivePaymentRequirements: false,
    canConfirmSales: false,
    placements,
    receipts,
    allocations,
    advertiserOptions,
    summary: buildFinancialManagementSummary(placements, receipts, allocations),
    emptyState: buildEmptyState(placements, receipts, allocations, advertiserOptions),
  };
}

async function loadStrictFinancialRows<T>(
  supabase: { rpc: (name: string, args: Record<string, unknown>) => PromiseLike<{ data: unknown; error: unknown }> },
  operation: string,
  rpcName: string,
  isRow: (value: unknown) => value is T,
  getId: (row: T) => string,
  organizationId: string,
  bigintFields: readonly string[] = [],
): Promise<T[]> {
  const rawRows = requireQueryArrayData(
    operation,
    await supabase.rpc(rpcName, { p_org_id: organizationId }),
  );
  const rows = rawRows.map((value) => {
    if (value === null || typeof value !== "object" || Array.isArray(value)) return value;
    const row = { ...(value as Record<string, unknown>) };
    for (const field of bigintFields) {
      const candidate = row[field];
      if (typeof candidate === "number" && Number.isSafeInteger(candidate) && candidate >= 0) {
        row[field] = String(candidate);
      }
    }
    return row;
  });

  return validateRows(operation, rows, isRow, getId);
}

export async function loadFinancialManagementPageData(): Promise<FinancialManagementPageData> {
  const { supabase, organizationId, membership } = await getCurrentContext();

  if (!canViewCampaignFinancials(membership.role)) {
    redirect("/payments?error=unauthorized");
  }

  const placements = await loadStrictFinancialRows(
    supabase,
    "financial management placement statuses",
    "list_placement_financial_statuses",
    isPlacementFinancialStatusRow,
    (row) => row.placement_id,
    organizationId,
    [
      "sale_price_cents", "required_amount_cents",
      "gross_allocated_amount_cents", "cleared_allocated_amount_cents",
      "reversed_amount_cents", "net_cleared_allocated_amount_cents",
    ],
  );
  const receipts = await loadStrictFinancialRows(
    supabase,
    "financial management receipt summaries",
    "list_payment_receipt_summaries",
    isPaymentReceiptSummaryRow,
    (row) => row.receipt_id,
    organizationId,
    [
      "gross_amount_cents", "total_allocated_amount_cents",
      "remaining_allocatable_amount_cents", "allocation_count",
    ],
  );
  const allocations = await loadStrictFinancialRows(
    supabase,
    "financial management allocation summaries",
    "list_payment_allocation_summaries",
    isPaymentAllocationSummaryRow,
    (row) => row.payment_allocation_id,
    organizationId,
    [
      "allocated_amount_cents", "reversed_amount_cents",
      "remaining_reversible_amount_cents", "reversal_count",
    ],
  );
  const advertiserOptions = await loadStrictFinancialRows(
    supabase,
    "financial management advertiser options",
    "list_payment_advertiser_options",
    isPaymentAdvertiserOptionRow,
    (row) => row.advertiser_id,
    organizationId,
  );

  return {
    ...buildFinancialManagementPageData({ placements, receipts, allocations, advertiserOptions }),
    canWaivePaymentRequirements:
      membership.role === "owner" || membership.role === "administrator",
    canConfirmSales:
      membership.role === "owner" || membership.role === "administrator",
  };
}

export async function loadPaymentNavigationFocus(
  navigationKey: string,
): Promise<PaymentNavigationFocus | null> {
  if (!COMMAND_CENTER_NAVIGATION_KEY.test(navigationKey)) return null;

  const { supabase, organizationId, membership } = await getCurrentContext();
  if (!canViewCampaignFinancials(membership.role)) {
    redirect("/payments?error=unauthorized");
  }

  const rows = requireQueryArrayData(
    "payment navigation focus",
    await supabase.rpc("resolve_command_center_payment_navigation", {
      p_org_id: organizationId,
      p_navigation_key: navigationKey,
    }),
  );
  if (rows.length === 0) return null;
  if (rows.length > 2000) {
    throw new ApplicationQueryError("payment navigation focus");
  }

  let actionCode: PaymentNavigationActionCode | null = null;
  let placementId: string | null = null;
  const receiptIds = new Set<string>();

  for (const value of rows) {
    if (!hasExactOwnDataKeys(value, PAYMENT_NAVIGATION_KEYS)
      || !PAYMENT_NAVIGATION_ACTIONS.has(value.action_code as PaymentNavigationActionCode)
      || !isCanonicalUuid(value.placement_id)
      || !(value.receipt_id === null || isCanonicalUuid(value.receipt_id))) {
      throw new ApplicationQueryError("payment navigation focus");
    }

    const rowAction = value.action_code as PaymentNavigationActionCode;
    if ((actionCode !== null && actionCode !== rowAction)
      || (placementId !== null && placementId !== value.placement_id)) {
      throw new ApplicationQueryError("payment navigation focus");
    }
    if ((rowAction === "financial_receipt_clear"
      || rowAction === "financial_receipt_allocate") && value.receipt_id === null) {
      throw new ApplicationQueryError("payment navigation focus");
    }
    if (rowAction !== "financial_receipt_clear"
      && rowAction !== "financial_receipt_allocate"
      && value.receipt_id !== null) {
      throw new ApplicationQueryError("payment navigation focus");
    }
    if (value.receipt_id !== null && receiptIds.has(value.receipt_id)) {
      throw new ApplicationQueryError("payment navigation focus");
    }

    actionCode = rowAction;
    placementId = value.placement_id;
    if (value.receipt_id !== null) receiptIds.add(value.receipt_id);
  }

  if (actionCode === null || placementId === null) {
    throw new ApplicationQueryError("payment navigation focus");
  }

  return { actionCode, placementId, receiptIds: [...receiptIds] };
}

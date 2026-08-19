"use client";

import { useEffect, useId, useRef, useState, type FormEvent } from "react";
import { useRouter } from "next/navigation";

import {
  allocatePaymentReceiptToPlacement,
  type AllocatePaymentReceiptInput,
  type FinancialMutationActionResult,
} from "@/app/actions";
import { validateFinancialMutationActionResult } from "@/components/payments/financial-action-result";
import { isCanonicalUuid } from "@/lib/validation";

export type AllocationPlacementManagementState =
  | "unpaid"
  | "partially_satisfied"
  | "allocated_uncleared";

export interface AllocatePaymentReceiptPlacementOption {
  placementId: string;
  campaignName: string;
  slotIdentifier: string;
  managementState: AllocationPlacementManagementState;
  formattedRequiredAmount: string;
  formattedNetClearedAmount: string;
}

export interface AllocatePaymentReceiptFormProps {
  receiptId: string;
  advertiserName: string;
  formattedRemainingAllocatable: string;
  receiptCleared: boolean;
  placementOptions: AllocatePaymentReceiptPlacementOption[];
  initialPlacementId?: string;
}

type AllocatePaymentReceiptLifecycle =
  | "idle"
  | "submitting"
  | "failed"
  | "terminal";

type AllocatePaymentReceiptState = {
  lifecycle: AllocatePaymentReceiptLifecycle;
  message: string;
  fieldErrors: Partial<Record<"placementId" | "allocatedAmount", string>>;
};

type AllocatePaymentReceiptDraft = {
  receiptId: string;
  placementId: string;
  allocatedAmount: string;
};

type AllocationAttemptRecord = {
  canonicalPayloadFingerprint: string;
  operationId: string;
};

type AllocatePaymentReceiptOperationLock = { current: boolean };

type ValidatedAllocatePaymentReceiptSubmission = {
  canonicalPayload: Omit<AllocatePaymentReceiptInput, "operationId">;
  actionPayload: Omit<AllocatePaymentReceiptInput, "operationId">;
};

export type AllocatePaymentReceiptOperationResult =
  | { started: false }
  | {
      started: true;
      result: FinancialMutationActionResult;
      terminal: boolean;
      refresh: boolean;
    };

const GENERIC_ALLOCATION_FAILURE = "The payment could not be allocated.";

const managementStateLabels: Record<
  AllocationPlacementManagementState,
  string
> = {
  unpaid: "Unpaid",
  partially_satisfied: "Partially satisfied",
  allocated_uncleared: "Allocated, not cleared",
};

function interruptedAllocationResult(): FinancialMutationActionResult {
  return {
    ok: false,
    message: GENERIC_ALLOCATION_FAILURE,
    refreshRecommended: false,
  };
}

function clientFailure(
  message: string,
  fieldErrors: Partial<Record<"placementId" | "allocatedAmount", string>>,
): FinancialMutationActionResult & { fieldErrors: Record<string, string[]> } {
  return {
    ok: false,
    message,
    refreshRecommended: false,
    fieldErrors: Object.fromEntries(
      Object.entries(fieldErrors)
        .filter((entry): entry is [string, string] => typeof entry[1] === "string")
        .map(([key, value]) => [key, [value]]),
    ),
  };
}

export function validateAllocatePaymentReceiptSubmission(
  draft: AllocatePaymentReceiptDraft,
):
  | { ok: true; value: ValidatedAllocatePaymentReceiptSubmission }
  | {
      ok: false;
      result: FinancialMutationActionResult & {
        fieldErrors: Record<string, string[]>;
      };
    } {
  if (!isCanonicalUuid(draft.receiptId)) {
    return {
      ok: false,
      result: {
        ok: false,
        message: "Select a valid payment receipt.",
        refreshRecommended: false,
        fieldErrors: {},
      },
    };
  }

  const normalizedPlacementId = draft.placementId.trim();
  const normalizedAllocatedAmount = draft.allocatedAmount.trim();
  const fieldErrors: Partial<Record<"placementId" | "allocatedAmount", string>> = {};

  if (!isCanonicalUuid(normalizedPlacementId)) {
    fieldErrors.placementId = "Select a placement requirement.";
  }
  if (normalizedAllocatedAmount.length === 0) {
    fieldErrors.allocatedAmount = "Enter an allocation amount.";
  }

  if (Object.keys(fieldErrors).length > 0) {
    return {
      ok: false,
      result: clientFailure("Review the allocation details.", fieldErrors),
    };
  }

  return {
    ok: true,
    value: {
      canonicalPayload: {
        receiptId: draft.receiptId,
        placementId: normalizedPlacementId,
        allocatedAmount: normalizedAllocatedAmount,
      },
      actionPayload: {
        receiptId: draft.receiptId,
        placementId: normalizedPlacementId,
        allocatedAmount: normalizedAllocatedAmount,
      },
    },
  };
}

export function resolveAllocationAttemptOperationId(
  canonicalPayload: Omit<AllocatePaymentReceiptInput, "operationId">,
  attemptRecord: AllocationAttemptRecord | null,
  createOperationId: () => string,
): { operationId: string; fingerprint: string } {
  const fingerprint = JSON.stringify(canonicalPayload);
  if (attemptRecord?.canonicalPayloadFingerprint === fingerprint) {
    return {
      operationId: attemptRecord.operationId,
      fingerprint,
    };
  }

  return {
    operationId: createOperationId(),
    fingerprint,
  };
}

export async function performAllocatePaymentReceiptOperation({
  draft,
  lock,
  attemptRef,
  submit,
  createOperationId,
  refresh,
  onStart,
  onResult,
}: {
  draft: AllocatePaymentReceiptDraft;
  lock: AllocatePaymentReceiptOperationLock;
  attemptRef: { current: AllocationAttemptRecord | null };
  submit: typeof allocatePaymentReceiptToPlacement;
  createOperationId: () => string;
  refresh: () => void;
  onStart?: () => void;
  onResult?: (result: FinancialMutationActionResult) => void;
}): Promise<AllocatePaymentReceiptOperationResult> {
  if (lock.current) return { started: false };
  lock.current = true;
  let terminal = false;
  let shouldRefresh = false;
  onStart?.();

  try {
    const validation = validateAllocatePaymentReceiptSubmission(draft);
    if (!validation.ok) {
      onResult?.(validation.result);
      return { started: true, result: validation.result, terminal: false, refresh: false };
    }

    const operation = resolveAllocationAttemptOperationId(
      validation.value.canonicalPayload,
      attemptRef.current,
      createOperationId,
    );
    attemptRef.current = {
      canonicalPayloadFingerprint: operation.fingerprint,
      operationId: operation.operationId,
    };

    const result = validateFinancialMutationActionResult(
      await submit({
        ...validation.value.actionPayload,
        operationId: operation.operationId,
      }),
    );
    terminal = result.ok;
    shouldRefresh = result.ok && result.refreshRecommended;
    onResult?.(result);

    if (shouldRefresh) {
      try {
        refresh();
      } catch {
        // Refresh is best effort after an authoritative success.
      }
    }

    return { started: true, result, terminal, refresh: shouldRefresh };
  } catch {
    const result = interruptedAllocationResult();
    onResult?.(result);
    return { started: true, result, terminal: false, refresh: false };
  } finally {
    if (!terminal) lock.current = false;
  }
}

export function AllocatePaymentReceiptForm({
  receiptId,
  advertiserName,
  formattedRemainingAllocatable,
  receiptCleared,
  placementOptions,
  initialPlacementId,
}: AllocatePaymentReceiptFormProps) {
  const router = useRouter();
  const baseId = useId();
  const operationLock = useRef(false);
  const attemptRef = useRef<AllocationAttemptRecord | null>(null);
  const trustedInitialPlacementId = initialPlacementId
    && placementOptions.some((option) => option.placementId === initialPlacementId)
    ? initialPlacementId
    : "";
  const [placementId, setPlacementId] = useState(trustedInitialPlacementId);
  const appliedInitialPlacementId = useRef(trustedInitialPlacementId);
  const [allocatedAmount, setAllocatedAmount] = useState("");
  const [state, setState] = useState<AllocatePaymentReceiptState>({
    lifecycle: "idle",
    message: "",
    fieldErrors: {},
  });

  const headingId = `${baseId}-heading`;
  const summaryId = `${baseId}-summary`;
  const warningId = `${baseId}-warning`;
  const statusId = `${baseId}-status`;
  const placementHelpId = `${baseId}-placement-help`;
  const amountHelpId = `${baseId}-amount-help`;
  const isPending = state.lifecycle === "submitting";
  const isTerminal = state.lifecycle === "terminal";

  useEffect(() => {
    if (state.lifecycle !== "idle"
      || appliedInitialPlacementId.current === trustedInitialPlacementId) return;
    appliedInitialPlacementId.current = trustedInitialPlacementId;
    setPlacementId(trustedInitialPlacementId);
  }, [state.lifecycle, trustedInitialPlacementId]);

  async function onSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    await performAllocatePaymentReceiptOperation({
      draft: {
        receiptId,
        placementId,
        allocatedAmount,
      },
      lock: operationLock,
      attemptRef,
      submit: allocatePaymentReceiptToPlacement,
      createOperationId: () => crypto.randomUUID(),
      refresh: () => router.refresh(),
      onStart: () => {
        setState({
          lifecycle: "submitting",
          message: "Recording payment allocation...",
          fieldErrors: {},
        });
      },
      onResult: (result) => {
        setState({
          lifecycle: result.ok ? "terminal" : "failed",
          message: result.message,
          fieldErrors: result.ok
            ? {}
            : {
                placementId: result.fieldErrors?.placementId?.[0],
                allocatedAmount: result.fieldErrors?.allocatedAmount?.[0],
              },
        });
      },
    });
  }

  return (
    <form
      onSubmit={onSubmit}
      aria-labelledby={headingId}
      className="mt-4 rounded-lg border border-emerald-200 bg-emerald-50 p-4"
    >
      <h4 id={headingId} className="text-sm font-bold text-slate-900">
        Allocate receipt to placement requirement
      </h4>
      <p id={summaryId} className="mt-2 text-sm text-slate-700">
        Allocate remaining receipt value for {advertiserName}. Remaining allocatable amount: {formattedRemainingAllocatable}.
      </p>
      {!receiptCleared && (
        <p
          id={warningId}
          className="mt-2 rounded-md border border-amber-300 bg-amber-50 px-2 py-1 text-sm font-semibold text-amber-800"
        >
          This allocation will not count toward payment satisfaction until the receipt is cleared.
        </p>
      )}
      <label className="mt-4 grid gap-1 text-sm font-semibold text-slate-900">
        Placement requirement
        <select
          value={placementId}
          onChange={(event) => setPlacementId(event.target.value)}
          disabled={isPending || isTerminal}
          aria-describedby={placementHelpId}
          className="rounded-lg border border-slate-300 bg-white px-3 py-2 font-normal text-slate-900 disabled:opacity-60"
        >
          <option value="">Select a placement requirement</option>
          {placementOptions.map((option) => (
            <option key={option.placementId} value={option.placementId}>
              {option.campaignName} - Slot {option.slotIdentifier} - {managementStateLabels[option.managementState]} - Required {option.formattedRequiredAmount} - Net cleared {option.formattedNetClearedAmount}
            </option>
          ))}
        </select>
        {state.fieldErrors.placementId ? (
          <p id={placementHelpId} role="alert" className="text-sm text-red-700">
            {state.fieldErrors.placementId}
          </p>
        ) : (
          <p id={placementHelpId} className="text-xs text-slate-600">
            Choose an eligible placement requirement for this advertiser and currency.
          </p>
        )}
      </label>
      <label className="mt-3 grid gap-1 text-sm font-semibold text-slate-900">
        Allocation amount
        <input
          type="text"
          value={allocatedAmount}
          onChange={(event) => setAllocatedAmount(event.target.value)}
          inputMode="decimal"
          autoComplete="off"
          disabled={isPending || isTerminal}
          aria-describedby={amountHelpId}
          className="rounded-lg border border-slate-300 bg-white px-3 py-2 font-normal text-slate-900 disabled:opacity-60"
        />
        {state.fieldErrors.allocatedAmount ? (
          <p id={amountHelpId} role="alert" className="text-sm text-red-700">
            {state.fieldErrors.allocatedAmount}
          </p>
        ) : (
          <p id={amountHelpId} className="text-xs text-slate-600">
            Enter the allocation amount using standard decimal currency format.
          </p>
        )}
      </label>
      <button
        type="submit"
        disabled={isPending || isTerminal}
        aria-describedby={`${summaryId} ${statusId}${receiptCleared ? "" : ` ${warningId}`}`}
        className="mt-4 rounded-lg bg-emerald-700 px-4 py-2 text-sm font-bold text-white disabled:opacity-60"
      >
        {isPending ? "Allocating payment..." : "Allocate payment"}
      </button>
      <p
        id={statusId}
        role={state.lifecycle === "failed" ? "alert" : "status"}
        aria-live="polite"
        className="mt-3 min-h-5 text-sm text-slate-700"
      >
        {state.message}
      </p>
    </form>
  );
}

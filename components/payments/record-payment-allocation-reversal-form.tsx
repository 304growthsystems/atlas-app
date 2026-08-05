"use client";

import { useId, useRef, useState, type FormEvent } from "react";
import { useRouter } from "next/navigation";

import {
  recordPaymentAllocationReversal,
  type FinancialMutationActionResult,
  type RecordPaymentAllocationReversalInput,
} from "@/app/actions";
import { validateFinancialMutationActionResult } from "@/components/payments/financial-action-result";
import {
  countUnicodeCodePoints,
  localDateTimeValueToIso,
} from "@/components/payments/record-payment-receipt-form";
import { isCanonicalUuid } from "@/lib/validation";

export interface RecordPaymentAllocationReversalFormProps {
  paymentAllocationId: string;
  advertiserName: string;
  campaignName: string;
  slotIdentifier: string;
  formattedAllocatedAmount: string;
  formattedReversedAmount: string;
  formattedRemainingReversibleAmount: string;
}

type ReversalType = "refund" | "dispute" | "chargeback";

type RecordPaymentAllocationReversalLifecycle =
  | "idle"
  | "submitting"
  | "failed"
  | "terminal";

type RecordPaymentAllocationReversalState = {
  lifecycle: RecordPaymentAllocationReversalLifecycle;
  message: string;
  fieldErrors: Partial<
    Record<"reversalType" | "reversalAmount" | "effectiveAt" | "reason", string>
  >;
};

type RecordPaymentAllocationReversalDraft = {
  paymentAllocationId: string;
  reversalType: string;
  reversalAmount: string;
  effectiveAtLocal: string;
  reason: string;
};

type ReversalAttemptRecord = {
  canonicalPayloadFingerprint: string;
  operationId: string;
};

type RecordPaymentAllocationReversalOperationLock = { current: boolean };

type ValidatedRecordPaymentAllocationReversalSubmission = {
  canonicalPayload: Omit<RecordPaymentAllocationReversalInput, "operationId">;
  actionPayload: Omit<RecordPaymentAllocationReversalInput, "operationId">;
};

export type RecordPaymentAllocationReversalOperationResult =
  | { started: false }
  | {
      started: true;
      result: FinancialMutationActionResult;
      terminal: boolean;
      refresh: boolean;
    };

const GENERIC_REVERSAL_FAILURE = "The payment reversal could not be recorded.";
const reversalTypeOptions: Array<{ value: ReversalType; label: string }> = [
  { value: "refund", label: "Refund" },
  { value: "dispute", label: "Dispute" },
  { value: "chargeback", label: "Chargeback" },
];
const reversalTypeValues = new Set<ReversalType>(
  reversalTypeOptions.map((option) => option.value),
);

function interruptedReversalResult(): FinancialMutationActionResult {
  return {
    ok: false,
    message: GENERIC_REVERSAL_FAILURE,
    refreshRecommended: false,
  };
}

function clientFailure(
  message: string,
  fieldErrors: Partial<
    Record<"reversalType" | "reversalAmount" | "effectiveAt" | "reason", string>
  >,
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

export function validateRecordPaymentAllocationReversalSubmission(
  draft: RecordPaymentAllocationReversalDraft,
):
  | { ok: true; value: ValidatedRecordPaymentAllocationReversalSubmission }
  | {
      ok: false;
      result: FinancialMutationActionResult & {
        fieldErrors: Record<string, string[]>;
      };
    } {
  if (!isCanonicalUuid(draft.paymentAllocationId)) {
    return {
      ok: false,
      result: {
        ok: false,
        message: "Select a valid payment allocation.",
        refreshRecommended: false,
        fieldErrors: {},
      },
    };
  }

  const normalizedType = draft.reversalType.trim().toLowerCase();
  const normalizedAmount = draft.reversalAmount.trim();
  const effectiveAtIso = localDateTimeValueToIso(draft.effectiveAtLocal);
  const normalizedReason = draft.reason.trim();

  const fieldErrors: Partial<
    Record<"reversalType" | "reversalAmount" | "effectiveAt" | "reason", string>
  > = {};

  if (!reversalTypeValues.has(normalizedType as ReversalType)) {
    fieldErrors.reversalType = "Select a supported reversal type.";
  }
  if (normalizedAmount.length === 0) {
    fieldErrors.reversalAmount = "Enter a reversal amount.";
  }
  if (!effectiveAtIso) {
    fieldErrors.effectiveAt = "Enter a valid date and time.";
  }
  if (normalizedReason.length === 0) {
    fieldErrors.reason = "Enter a reason.";
  } else if (countUnicodeCodePoints(normalizedReason) > 1000) {
    fieldErrors.reason = "Reason must be 1,000 characters or fewer.";
  }

  if (Object.keys(fieldErrors).length > 0) {
    return {
      ok: false,
      result: clientFailure("Review the payment reversal details.", fieldErrors),
    };
  }

  const canonicalEffectiveAt = effectiveAtIso as string;

  return {
    ok: true,
    value: {
      canonicalPayload: {
        paymentAllocationId: draft.paymentAllocationId,
        reversalType: normalizedType as ReversalType,
        reversalAmount: normalizedAmount,
        effectiveAt: canonicalEffectiveAt,
        reason: normalizedReason,
      },
      actionPayload: {
        paymentAllocationId: draft.paymentAllocationId,
        reversalType: normalizedType as ReversalType,
        reversalAmount: normalizedAmount,
        effectiveAt: canonicalEffectiveAt,
        reason: normalizedReason,
      },
    },
  };
}

export function resolveReversalAttemptOperationId(
  canonicalPayload: Omit<RecordPaymentAllocationReversalInput, "operationId">,
  attemptRecord: ReversalAttemptRecord | null,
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

export async function performRecordPaymentAllocationReversalOperation({
  draft,
  lock,
  attemptRef,
  submit,
  createOperationId,
  refresh,
  onStart,
  onResult,
}: {
  draft: RecordPaymentAllocationReversalDraft;
  lock: RecordPaymentAllocationReversalOperationLock;
  attemptRef: { current: ReversalAttemptRecord | null };
  submit: typeof recordPaymentAllocationReversal;
  createOperationId: () => string;
  refresh: () => void;
  onStart?: () => void;
  onResult?: (result: FinancialMutationActionResult) => void;
}): Promise<RecordPaymentAllocationReversalOperationResult> {
  if (lock.current) return { started: false };
  lock.current = true;
  let terminal = false;
  let shouldRefresh = false;
  onStart?.();

  try {
    const validation = validateRecordPaymentAllocationReversalSubmission(draft);
    if (!validation.ok) {
      onResult?.(validation.result);
      return { started: true, result: validation.result, terminal: false, refresh: false };
    }

    const operation = resolveReversalAttemptOperationId(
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
    const result = interruptedReversalResult();
    onResult?.(result);
    return { started: true, result, terminal: false, refresh: false };
  } finally {
    if (!terminal) lock.current = false;
  }
}

export function RecordPaymentAllocationReversalForm({
  paymentAllocationId,
  advertiserName,
  campaignName,
  slotIdentifier,
  formattedAllocatedAmount,
  formattedReversedAmount,
  formattedRemainingReversibleAmount,
}: RecordPaymentAllocationReversalFormProps) {
  const router = useRouter();
  const baseId = useId();
  const operationLock = useRef(false);
  const attemptRef = useRef<ReversalAttemptRecord | null>(null);
  const [reversalType, setReversalType] = useState("");
  const [reversalAmount, setReversalAmount] = useState("");
  const [effectiveAtLocal, setEffectiveAtLocal] = useState("");
  const [reason, setReason] = useState("");
  const [state, setState] = useState<RecordPaymentAllocationReversalState>({
    lifecycle: "idle",
    message: "",
    fieldErrors: {},
  });

  const headingId = `${baseId}-heading`;
  const summaryId = `${baseId}-summary`;
  const statusId = `${baseId}-status`;
  const typeHelpId = `${baseId}-type-help`;
  const amountHelpId = `${baseId}-amount-help`;
  const timestampHelpId = `${baseId}-timestamp-help`;
  const reasonHelpId = `${baseId}-reason-help`;
  const isPending = state.lifecycle === "submitting";
  const isTerminal = state.lifecycle === "terminal";

  async function onSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    await performRecordPaymentAllocationReversalOperation({
      draft: {
        paymentAllocationId,
        reversalType,
        reversalAmount,
        effectiveAtLocal,
        reason,
      },
      lock: operationLock,
      attemptRef,
      submit: recordPaymentAllocationReversal,
      createOperationId: () => crypto.randomUUID(),
      refresh: () => router.refresh(),
      onStart: () => {
        setState({
          lifecycle: "submitting",
          message: "Recording payment reversal...",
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
                reversalType: result.fieldErrors?.reversalType?.[0],
                reversalAmount: result.fieldErrors?.reversalAmount?.[0],
                effectiveAt: result.fieldErrors?.effectiveAt?.[0],
                reason: result.fieldErrors?.reason?.[0],
              },
        });
        if (result.ok) {
          setReason("");
        }
      },
    });
  }

  return (
    <form
      onSubmit={onSubmit}
      aria-labelledby={headingId}
      className="mt-4 rounded-lg border border-rose-200 bg-rose-50 p-4"
    >
      <h4 id={headingId} className="text-sm font-bold text-slate-900">
        Record allocation reversal evidence
      </h4>
      <p id={summaryId} className="mt-2 text-sm text-slate-700">
        {advertiserName} in {campaignName}, Slot {slotIdentifier}. Allocated: {formattedAllocatedAmount}. Reversed: {formattedReversedAmount}. Remaining reversible: {formattedRemainingReversibleAmount}.
      </p>
      <label className="mt-4 grid gap-1 text-sm font-semibold text-slate-900">
        Reversal type
        <select
          value={reversalType}
          onChange={(event) => setReversalType(event.target.value)}
          disabled={isPending || isTerminal}
          aria-describedby={typeHelpId}
          className="rounded-lg border border-slate-300 bg-white px-3 py-2 font-normal text-slate-900 disabled:opacity-60"
        >
          <option value="">Select a reversal type</option>
          {reversalTypeOptions.map((option) => (
            <option key={option.value} value={option.value}>{option.label}</option>
          ))}
        </select>
        {state.fieldErrors.reversalType ? (
          <p id={typeHelpId} role="alert" className="text-sm text-red-700">
            {state.fieldErrors.reversalType}
          </p>
        ) : (
          <p id={typeHelpId} className="text-xs text-slate-600">
            Choose refund, dispute, or chargeback.
          </p>
        )}
      </label>
      <label className="mt-3 grid gap-1 text-sm font-semibold text-slate-900">
        Reversal amount
        <input
          type="text"
          value={reversalAmount}
          onChange={(event) => setReversalAmount(event.target.value)}
          inputMode="decimal"
          autoComplete="off"
          disabled={isPending || isTerminal}
          aria-describedby={amountHelpId}
          className="rounded-lg border border-slate-300 bg-white px-3 py-2 font-normal text-slate-900 disabled:opacity-60"
        />
        {state.fieldErrors.reversalAmount ? (
          <p id={amountHelpId} role="alert" className="text-sm text-red-700">
            {state.fieldErrors.reversalAmount}
          </p>
        ) : (
          <p id={amountHelpId} className="text-xs text-slate-600">
            Enter the reversal amount using standard decimal currency format.
          </p>
        )}
      </label>
      <label className="mt-3 grid gap-1 text-sm font-semibold text-slate-900">
        Effective date and time
        <input
          type="datetime-local"
          value={effectiveAtLocal}
          onChange={(event) => setEffectiveAtLocal(event.target.value)}
          disabled={isPending || isTerminal}
          aria-describedby={timestampHelpId}
          className="rounded-lg border border-slate-300 bg-white px-3 py-2 font-normal text-slate-900 disabled:opacity-60"
        />
        {state.fieldErrors.effectiveAt ? (
          <p id={timestampHelpId} role="alert" className="text-sm text-red-700">
            {state.fieldErrors.effectiveAt}
          </p>
        ) : (
          <p id={timestampHelpId} className="text-xs text-slate-600">
            Enter the local occurrence date and time.
          </p>
        )}
      </label>
      <label className="mt-3 grid gap-1 text-sm font-semibold text-slate-900">
        Reason
        <textarea
          value={reason}
          onChange={(event) => setReason(event.target.value)}
          disabled={isPending || isTerminal}
          rows={3}
          aria-describedby={reasonHelpId}
          className="rounded-lg border border-slate-300 bg-white px-3 py-2 font-normal text-slate-900 disabled:opacity-60"
        />
        {state.fieldErrors.reason ? (
          <p id={reasonHelpId} role="alert" className="text-sm text-red-700">
            {state.fieldErrors.reason}
          </p>
        ) : (
          <p id={reasonHelpId} className="text-xs text-slate-600">
            Provide reversal evidence context.
          </p>
        )}
      </label>
      <button
        type="submit"
        disabled={isPending || isTerminal}
        aria-describedby={`${summaryId} ${statusId}`}
        className="mt-4 rounded-lg bg-rose-700 px-4 py-2 text-sm font-bold text-white disabled:opacity-60"
      >
        {isPending ? "Recording reversal..." : "Record reversal"}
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

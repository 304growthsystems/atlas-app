"use client";

import { useId, useRef, useState, type FormEvent } from "react";
import { useRouter } from "next/navigation";

import {
  waivePlacementPaymentRequirement,
  type FinancialMutationActionResult,
  type WaivePlacementPaymentRequirementInput,
} from "@/app/actions";
import { validateFinancialMutationActionResult } from "@/components/payments/financial-action-result";
import { countUnicodeCodePoints } from "@/components/payments/record-payment-receipt-form";
import { isCanonicalUuid } from "@/lib/validation";

export interface WaivePaymentRequirementFormProps {
  placementId: string;
  advertiserName: string;
  campaignName: string;
  slotIdentifier: string;
  formattedRequiredAmount: string;
  formattedNetClearedAmount: string;
}

type WaiverLifecycle = "idle" | "submitting" | "failed" | "terminal";

type WaiverState = {
  lifecycle: WaiverLifecycle;
  message: string;
  reasonError?: string;
};

type WaiverDraft = {
  placementId: string;
  reason: string;
};

type WaiverAttemptRecord = {
  canonicalPayloadFingerprint: string;
  operationId: string;
};

type WaiverOperationLock = { current: boolean };

type ValidatedWaiverSubmission = {
  canonicalPayload: Omit<WaivePlacementPaymentRequirementInput, "operationId">;
  actionPayload: Omit<WaivePlacementPaymentRequirementInput, "operationId">;
};

export type WaiverOperationResult =
  | { started: false }
  | {
      started: true;
      result: FinancialMutationActionResult;
      terminal: boolean;
      refresh: boolean;
    };

const GENERIC_WAIVER_FAILURE = "The payment requirement could not be waived.";

function interruptedWaiverResult(): FinancialMutationActionResult {
  return {
    ok: false,
    message: GENERIC_WAIVER_FAILURE,
    refreshRecommended: false,
  };
}

function clientFailure(
  message: string,
  reasonError?: string,
): FinancialMutationActionResult {
  return {
    ok: false,
    message,
    ...(reasonError ? { fieldErrors: { reason: [reasonError] } } : {}),
    refreshRecommended: false,
  };
}

export function validateWaiverSubmission(
  draft: WaiverDraft,
):
  | { ok: true; value: ValidatedWaiverSubmission }
  | { ok: false; result: FinancialMutationActionResult } {
  if (!isCanonicalUuid(draft.placementId)) {
    return {
      ok: false,
      result: clientFailure("Select a valid placement."),
    };
  }

  const normalizedReason = draft.reason.trim();
  if (normalizedReason.length === 0) {
    return {
      ok: false,
      result: clientFailure("Review the payment waiver details.", "Enter a reason."),
    };
  }
  if (countUnicodeCodePoints(normalizedReason) > 1000) {
    return {
      ok: false,
      result: clientFailure(
        "Review the payment waiver details.",
        "Reason must be 1,000 characters or fewer.",
      ),
    };
  }

  const payload = {
    placementId: draft.placementId,
    reason: normalizedReason,
  };

  return {
    ok: true,
    value: {
      canonicalPayload: payload,
      actionPayload: payload,
    },
  };
}

export function resolveWaiverAttemptOperationId(
  canonicalPayload: Omit<WaivePlacementPaymentRequirementInput, "operationId">,
  attemptRecord: WaiverAttemptRecord | null,
  createOperationId: () => string,
): { operationId: string; fingerprint: string } {
  const fingerprint = JSON.stringify(canonicalPayload);
  if (attemptRecord?.canonicalPayloadFingerprint === fingerprint) {
    return { operationId: attemptRecord.operationId, fingerprint };
  }

  return { operationId: createOperationId(), fingerprint };
}

export async function performWaiverOperation({
  draft,
  lock,
  attemptRef,
  submit,
  createOperationId,
  refresh,
  onStart,
  onResult,
}: {
  draft: WaiverDraft;
  lock: WaiverOperationLock;
  attemptRef: { current: WaiverAttemptRecord | null };
  submit: typeof waivePlacementPaymentRequirement;
  createOperationId: () => string;
  refresh: () => void;
  onStart?: () => void;
  onResult?: (result: FinancialMutationActionResult) => void;
}): Promise<WaiverOperationResult> {
  if (lock.current) return { started: false };
  lock.current = true;
  let terminal = false;
  let shouldRefresh = false;
  onStart?.();

  try {
    const validation = validateWaiverSubmission(draft);
    if (!validation.ok) {
      onResult?.(validation.result);
      return {
        started: true,
        result: validation.result,
        terminal: false,
        refresh: false,
      };
    }

    const operation = resolveWaiverAttemptOperationId(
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

    return {
      started: true,
      result,
      terminal,
      refresh: shouldRefresh,
    };
  } catch {
    const result = interruptedWaiverResult();
    onResult?.(result);
    return {
      started: true,
      result,
      terminal: false,
      refresh: false,
    };
  } finally {
    if (!terminal) lock.current = false;
  }
}

export function WaivePaymentRequirementForm({
  placementId,
  advertiserName,
  campaignName,
  slotIdentifier,
  formattedRequiredAmount,
  formattedNetClearedAmount,
}: WaivePaymentRequirementFormProps) {
  const router = useRouter();
  const baseId = useId();
  const operationLock = useRef(false);
  const attemptRef = useRef<WaiverAttemptRecord | null>(null);
  const [reason, setReason] = useState("");
  const [state, setState] = useState<WaiverState>({
    lifecycle: "idle",
    message: "",
  });

  const headingId = `${baseId}-heading`;
  const summaryId = `${baseId}-summary`;
  const reasonHelpId = `${baseId}-reason-help`;
  const statusId = `${baseId}-status`;
  const isPending = state.lifecycle === "submitting";
  const isTerminal = state.lifecycle === "terminal";

  async function onSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    await performWaiverOperation({
      draft: { placementId, reason },
      lock: operationLock,
      attemptRef,
      submit: waivePlacementPaymentRequirement,
      createOperationId: () => crypto.randomUUID(),
      refresh: () => router.refresh(),
      onStart: () => {
        setState({
          lifecycle: "submitting",
          message: "Waiving the full payment requirement...",
        });
      },
      onResult: (result) => {
        setState({
          lifecycle: result.ok ? "terminal" : "failed",
          message: result.message,
          reasonError: result.ok ? undefined : result.fieldErrors?.reason?.[0],
        });
        if (result.ok) setReason("");
      },
    });
  }

  return (
    <form
      onSubmit={onSubmit}
      aria-labelledby={headingId}
      className="mt-4 rounded-lg border border-violet-200 bg-violet-50 p-4"
    >
      <h4 id={headingId} className="text-sm font-bold text-slate-900">
        Waive full payment requirement
      </h4>
      <p id={summaryId} className="mt-2 text-sm text-slate-700">
        {advertiserName} in {campaignName}, Slot {slotIdentifier}. Required: {formattedRequiredAmount}. Net cleared: {formattedNetClearedAmount}.
      </p>
      <p className="mt-2 text-sm text-slate-700">
        This waiver satisfies the entire immutable payment requirement. It does not create receipt or cleared-payment evidence, and it cannot be edited or partially applied through this workflow.
      </p>
      <label className="mt-4 grid gap-1 text-sm font-semibold text-slate-900">
        Waiver reason
        <textarea
          value={reason}
          onChange={(event) => setReason(event.target.value)}
          disabled={isPending || isTerminal}
          rows={3}
          aria-describedby={reasonHelpId}
          className="rounded-lg border border-slate-300 bg-white px-3 py-2 font-normal text-slate-900 disabled:opacity-60"
        />
        {state.reasonError ? (
          <p id={reasonHelpId} role="alert" className="text-sm text-red-700">
            {state.reasonError}
          </p>
        ) : (
          <p id={reasonHelpId} className="text-xs text-slate-600">
            Provide the reason for the full-payment waiver. Maximum 1,000 characters.
          </p>
        )}
      </label>
      <button
        type="submit"
        disabled={isPending || isTerminal}
        aria-describedby={`${summaryId} ${statusId}`}
        className="mt-4 rounded-lg bg-violet-700 px-4 py-2 text-sm font-bold text-white disabled:opacity-60"
      >
        {isPending ? "Waiving requirement..." : "Waive full requirement"}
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

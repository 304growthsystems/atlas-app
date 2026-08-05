"use client";

import { useId, useRef, useState, type FormEvent } from "react";
import { useRouter } from "next/navigation";

import {
  ensurePlacementPaymentRequirement,
  type FinancialMutationActionResult,
} from "@/app/actions";
import { validateFinancialMutationActionResult } from "@/components/payments/financial-action-result";
import { isCanonicalUuid } from "@/lib/validation";

export interface EnsurePaymentRequirementFormProps {
  placementId: string;
  advertiserName: string;
  campaignName: string;
  slotIdentifier: string;
  formattedSalePrice: string;
}

type EnsurePaymentRequirementLifecycle =
  | "idle"
  | "submitting"
  | "failed"
  | "terminal";

type EnsurePaymentRequirementState = {
  lifecycle: EnsurePaymentRequirementLifecycle;
  message: string;
};

type EnsurePaymentRequirementOperationLock = { current: boolean };

export type EnsurePaymentRequirementOperationResult =
  | { started: false }
  | {
      started: true;
      result: FinancialMutationActionResult;
      terminal: boolean;
      refresh: boolean;
    };

const GENERIC_REQUIREMENT_FAILURE =
  "The payment requirement could not be established.";

function invalidPlacementResult(): FinancialMutationActionResult {
  return {
    ok: false,
    message: "Select a valid placement.",
    refreshRecommended: false,
  };
}

function interruptedRequirementResult(): FinancialMutationActionResult {
  return {
    ok: false,
    message: GENERIC_REQUIREMENT_FAILURE,
    refreshRecommended: false,
  };
}

export async function performEnsurePaymentRequirementOperation({
  placementId,
  lock,
  submit,
  refresh,
  onStart,
  onResult,
}: {
  placementId: string;
  lock: EnsurePaymentRequirementOperationLock;
  submit: typeof ensurePlacementPaymentRequirement;
  refresh: () => void;
  onStart?: () => void;
  onResult?: (result: FinancialMutationActionResult) => void;
}): Promise<EnsurePaymentRequirementOperationResult> {
  if (lock.current) return { started: false };
  lock.current = true;
  let terminal = false;
  let shouldRefresh = false;
  onStart?.();

  try {
    if (!isCanonicalUuid(placementId)) {
      const result = invalidPlacementResult();
      onResult?.(result);
      return { started: true, result, terminal: false, refresh: false };
    }

    const result = validateFinancialMutationActionResult(
      await submit({ placementId }),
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
    const result = interruptedRequirementResult();
    onResult?.(result);
    return { started: true, result, terminal: false, refresh: false };
  } finally {
    if (!terminal) lock.current = false;
  }
}

export function EnsurePaymentRequirementForm({
  placementId,
  advertiserName,
  campaignName,
  slotIdentifier,
  formattedSalePrice,
}: EnsurePaymentRequirementFormProps) {
  const router = useRouter();
  const baseId = useId();
  const operationLock = useRef(false);
  const [state, setState] = useState<EnsurePaymentRequirementState>({
    lifecycle: "idle",
    message: "",
  });

  const headingId = `${baseId}-heading`;
  const summaryId = `${baseId}-summary`;
  const statusId = `${baseId}-status`;
  const isPending = state.lifecycle === "submitting";
  const isTerminal = state.lifecycle === "terminal";

  async function onSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    await performEnsurePaymentRequirementOperation({
      placementId,
      lock: operationLock,
      submit: ensurePlacementPaymentRequirement,
      refresh: () => router.refresh(),
      onStart: () => {
        setState({
          lifecycle: "submitting",
          message: "Creating payment requirement...",
        });
      },
      onResult: (result) => {
        setState({
          lifecycle: result.ok ? "terminal" : "failed",
          message: result.message,
        });
      },
    });
  }

  return (
    <form
      onSubmit={onSubmit}
      aria-labelledby={headingId}
      className="mt-4 rounded-lg border border-amber-200 bg-amber-50 p-4"
    >
      <div className="space-y-2">
        <h4 id={headingId} className="text-sm font-bold text-slate-900">
          Create payment requirement
        </h4>
        <p id={summaryId} className="text-sm text-slate-700">
          {advertiserName} in {campaignName}, Slot {slotIdentifier}, will use the
          authoritative full Placement sale price of {formattedSalePrice}.
        </p>
      </div>
      <button
        type="submit"
        disabled={isPending || isTerminal}
        aria-describedby={`${summaryId} ${statusId}`}
        className="mt-3 rounded-lg bg-amber-700 px-4 py-2 text-sm font-bold text-white disabled:opacity-60"
      >
        {isPending ? "Creating payment requirement..." : "Create payment requirement"}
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

"use client";

import {
  startTransition,
  useId,
  useRef,
  useState,
  useSyncExternalStore,
  type FormEvent,
} from "react";
import { useRouter } from "next/navigation";

import {
  clearPaymentReceipt,
  type ClearPaymentReceiptInput,
  type FinancialMutationActionResult,
} from "@/app/actions";
import { validateFinancialMutationActionResult } from "@/components/payments/financial-action-result";
import {
  countUnicodeCodePoints,
  localDateTimeValueToIso,
} from "@/components/payments/record-payment-receipt-form";
import { isCanonicalUuid } from "@/lib/validation";

export interface ClearPaymentReceiptFormProps {
  receiptId: string;
  advertiserName: string;
  formattedGrossAmount: string;
  receivedAtDisplay: string;
}

type ClearPaymentReceiptLifecycle =
  | "idle"
  | "submitting"
  | "failed"
  | "terminal";

type ClearPaymentReceiptState = {
  lifecycle: ClearPaymentReceiptLifecycle;
  message: string;
  fieldErrors: Partial<Record<"clearedAt" | "clearanceReference", string>>;
};

type ClearPaymentReceiptOperationLock = { current: boolean };

type ClearPaymentReceiptDraft = {
  receiptId: string;
  clearedAtLocal: string;
  clearanceReference: string;
};

export type ClearPaymentReceiptOperationResult =
  | { started: false }
  | {
      started: true;
      result: FinancialMutationActionResult;
      terminal: boolean;
      refresh: boolean;
    };

const GENERIC_CLEARANCE_FAILURE = "The payment receipt could not be cleared.";
const subscribeToHydration = () => () => {};

function useIsHydrated() {
  return useSyncExternalStore(
    subscribeToHydration,
    () => true,
    () => false,
  );
}

function interruptedClearanceResult(): FinancialMutationActionResult {
  return {
    ok: false,
    message: GENERIC_CLEARANCE_FAILURE,
    refreshRecommended: false,
  };
}

function validateClearPaymentReceiptSubmission(
  draft: ClearPaymentReceiptDraft,
):
  | { ok: true; value: ClearPaymentReceiptInput }
  | {
      ok: false;
      result: FinancialMutationActionResult & {
        fieldErrors: Record<string, string[]>;
      };
    } {
  const fieldErrors: Partial<Record<"clearedAt" | "clearanceReference", string>> = {};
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

  const clearedAt = localDateTimeValueToIso(draft.clearedAtLocal);
  const normalizedReference = draft.clearanceReference.trim();
  if (!clearedAt) {
    fieldErrors.clearedAt = "Enter a valid date and time.";
  }
  if (countUnicodeCodePoints(normalizedReference) > 160) {
    fieldErrors.clearanceReference = "Clearance reference must be 160 characters or fewer.";
  }

  if (Object.keys(fieldErrors).length > 0) {
    return {
      ok: false,
      result: {
        ok: false,
        message: "Review the payment receipt clearance details.",
        refreshRecommended: false,
        fieldErrors: Object.fromEntries(
          Object.entries(fieldErrors)
            .filter((entry): entry is [string, string] => typeof entry[1] === "string")
            .map(([key, value]) => [key, [value]]),
        ),
      },
    };
  }

  const canonicalClearedAt = clearedAt as string;

  return {
    ok: true,
    value: {
      receiptId: draft.receiptId,
      clearedAt: canonicalClearedAt,
      clearanceReference: normalizedReference.length > 0 ? normalizedReference : null,
    },
  };
}

export async function performClearPaymentReceiptOperation({
  draft,
  lock,
  submit,
  refresh,
  onStart,
  onResult,
}: {
  draft: ClearPaymentReceiptDraft;
  lock: ClearPaymentReceiptOperationLock;
  submit: typeof clearPaymentReceipt;
  refresh: () => void;
  onStart?: () => void;
  onResult?: (result: FinancialMutationActionResult) => void;
}): Promise<ClearPaymentReceiptOperationResult> {
  if (lock.current) return { started: false };
  lock.current = true;
  let terminal = false;
  let shouldRefresh = false;
  onStart?.();

  try {
    const validation = validateClearPaymentReceiptSubmission(draft);
    if (!validation.ok) {
      onResult?.(validation.result);
      return { started: true, result: validation.result, terminal: false, refresh: false };
    }

    const result = validateFinancialMutationActionResult(
      await submit(validation.value),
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
    const result = interruptedClearanceResult();
    onResult?.(result);
    return { started: true, result, terminal: false, refresh: false };
  } finally {
    if (!terminal) lock.current = false;
  }
}

export function ClearPaymentReceiptForm({
  receiptId,
  advertiserName,
  formattedGrossAmount,
  receivedAtDisplay,
}: ClearPaymentReceiptFormProps) {
  const router = useRouter();
  const baseId = useId();
  const operationLock = useRef(false);
  const isHydrated = useIsHydrated();
  const [clearedAtLocal, setClearedAtLocal] = useState("");
  const [clearanceReference, setClearanceReference] = useState("");
  const [state, setState] = useState<ClearPaymentReceiptState>({
    lifecycle: "idle",
    message: "",
    fieldErrors: {},
  });

  const headingId = `${baseId}-heading`;
  const helperId = `${baseId}-helper`;
  const statusId = `${baseId}-status`;
  const timestampHelpId = `${baseId}-timestamp-help`;
  const referenceHelpId = `${baseId}-reference-help`;
  const isPending = state.lifecycle === "submitting";
  const isTerminal = state.lifecycle === "terminal";
  const controlsDisabled = !isHydrated || isPending || isTerminal;

  async function onSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    await performClearPaymentReceiptOperation({
      draft: {
        receiptId,
        clearedAtLocal,
        clearanceReference,
      },
      lock: operationLock,
      submit: clearPaymentReceipt,
      refresh: () => startTransition(() => {
        try {
          router.refresh();
        } catch {
          // The authoritative mutation succeeded even if presentation refresh fails.
        }
      }),
      onStart: () => {
        setState({
          lifecycle: "submitting",
          message: "Recording receipt clearance...",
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
                clearedAt: result.fieldErrors?.clearedAt?.[0],
                clearanceReference: result.fieldErrors?.clearanceReference?.[0],
              },
        });
      },
    });
  }

  return (
    <form
      className="mt-4 rounded-lg border border-slate-200 bg-slate-50 p-4"
      onSubmit={onSubmit}
      aria-labelledby={headingId}
    >
      <h4 id={headingId} className="text-sm font-bold text-slate-900">
        Clear payment receipt
      </h4>
      <p id={helperId} className="mt-2 text-sm text-slate-600">
        Clear the authoritative receipt amount of {formattedGrossAmount} for {advertiserName}. Received {receivedAtDisplay}.
      </p>
      <label className="mt-4 grid gap-1 text-sm font-semibold text-slate-900">
        Cleared date and time
        <input
          type="datetime-local"
          value={clearedAtLocal}
          onChange={(event) => setClearedAtLocal(event.target.value)}
          disabled={controlsDisabled}
          aria-describedby={timestampHelpId}
          className="rounded-lg border border-slate-300 bg-white px-3 py-2 font-normal text-slate-900 disabled:opacity-60"
        />
        {state.fieldErrors.clearedAt ? (
          <p id={timestampHelpId} role="alert" className="text-sm text-red-700">
            {state.fieldErrors.clearedAt}
          </p>
        ) : (
          <span id={timestampHelpId} className="min-h-5" />
        )}
      </label>
      <label className="mt-4 grid gap-1 text-sm font-semibold text-slate-900">
        Clearance reference (optional)
        <input
          type="text"
          autoComplete="off"
          maxLength={160}
          value={clearanceReference}
          onChange={(event) => setClearanceReference(event.target.value)}
          disabled={controlsDisabled}
          aria-describedby={referenceHelpId}
          className="rounded-lg border border-slate-300 bg-white px-3 py-2 font-normal text-slate-900 disabled:opacity-60"
        />
        <p id={referenceHelpId} className="text-xs text-slate-500">
          A client-side length check helps before submission. The server remains authoritative.
        </p>
        {state.fieldErrors.clearanceReference && (
          <p role="alert" className="text-sm text-red-700">
            {state.fieldErrors.clearanceReference}
          </p>
        )}
      </label>
      <button
        type="submit"
        disabled={controlsDisabled}
        aria-describedby={`${helperId} ${statusId}`}
        className="mt-4 rounded-lg bg-slate-900 px-4 py-2 text-sm font-bold text-white disabled:opacity-60"
      >
        {isPending ? "Recording receipt clearance..." : "Record receipt clearance"}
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

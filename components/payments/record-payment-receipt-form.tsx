"use client";

import { useId, useRef, useState, type FormEvent } from "react";
import { useRouter } from "next/navigation";

import {
  recordPaymentReceipt,
  type FinancialMutationActionResult,
  type RecordPaymentReceiptInput,
} from "@/app/actions";
import { validateFinancialMutationActionResult } from "@/components/payments/financial-action-result";
import { isCanonicalUuid } from "@/lib/validation";

export interface RecordPaymentReceiptAdvertiserOption {
  advertiserId: string;
  advertiserName: string;
}

export interface RecordPaymentReceiptFormProps {
  advertiserOptions: RecordPaymentReceiptAdvertiserOption[];
}

export type RecordPaymentReceiptLifecycle =
  | "idle"
  | "submitting"
  | "failed"
  | "terminal";

type RecordPaymentReceiptState = {
  lifecycle: RecordPaymentReceiptLifecycle;
  message: string;
  fieldErrors: Partial<Record<RecordPaymentReceiptFieldName, string>>;
};

type RecordPaymentReceiptFieldName =
  | "advertiserId"
  | "grossAmount"
  | "currency"
  | "receivedAt"
  | "paymentMethod"
  | "reference";

type RecordPaymentReceiptDraft = {
  advertiserId: string;
  grossAmount: string;
  currency: string;
  receivedAtLocal: string;
  paymentMethod: string;
  reference: string;
};

type ReceiptAttemptRecord = {
  canonicalPayloadFingerprint: string;
  operationId: string;
};

type RecordPaymentReceiptOperationLock = { current: boolean };

type ValidatedRecordPaymentReceiptSubmission = {
  canonicalPayload: Omit<RecordPaymentReceiptInput, "operationId">;
  actionPayload: Omit<RecordPaymentReceiptInput, "operationId">;
};

export type RecordPaymentReceiptOperationResult =
  | { started: false }
  | {
      started: true;
      result: FinancialMutationActionResult;
      terminal: boolean;
      refresh: boolean;
    };

const GENERIC_RECEIPT_FAILURE = "The payment receipt could not be recorded.";
const paymentMethodOptions = [
  { value: "cash", label: "Cash" },
  { value: "check", label: "Check" },
  { value: "ach", label: "ACH" },
  { value: "card", label: "Card" },
  { value: "money_order", label: "Money order" },
  { value: "other", label: "Other" },
] as const;
const paymentMethodValues = new Set<string>(
  paymentMethodOptions.map((option) => option.value),
);

function interruptedReceiptResult(): FinancialMutationActionResult {
  return {
    ok: false,
    message: GENERIC_RECEIPT_FAILURE,
    refreshRecommended: false,
  };
}

function clientFailure(
  message: string,
  fieldErrors: Partial<Record<RecordPaymentReceiptFieldName, string>>,
): FinancialMutationActionResult & { fieldErrors: Record<string, string[]> } {
  return {
    ok: false,
    message,
    fieldErrors: Object.fromEntries(
      Object.entries(fieldErrors)
        .filter((entry): entry is [string, string] => typeof entry[1] === "string")
        .map(([key, value]) => [key, [value]]),
    ),
    refreshRecommended: false,
  };
}

export function countUnicodeCodePoints(value: string): number {
  return Array.from(value).length;
}

export function localDateTimeValueToIso(value: string): string | null {
  const match = value.match(
    /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::(\d{2})(?:\.(\d{1,3}))?)?$/,
  );
  if (!match) return null;

  const [
    ,
    year,
    month,
    day,
    hour,
    minute,
    second = "00",
    millisecond = "0",
  ] = match;
  const parsed = new Date(
    Number(year),
    Number(month) - 1,
    Number(day),
    Number(hour),
    Number(minute),
    Number(second),
    Number(millisecond.padEnd(3, "0")),
  );

  if (
    Number.isNaN(parsed.getTime())
    || parsed.getFullYear() !== Number(year)
    || parsed.getMonth() !== Number(month) - 1
    || parsed.getDate() !== Number(day)
    || parsed.getHours() !== Number(hour)
    || parsed.getMinutes() !== Number(minute)
    || parsed.getSeconds() !== Number(second)
  ) {
    return null;
  }

  return parsed.toISOString();
}

export function validateRecordPaymentReceiptSubmission(
  draft: RecordPaymentReceiptDraft,
):
  | { ok: true; value: ValidatedRecordPaymentReceiptSubmission }
  | {
      ok: false;
      result: FinancialMutationActionResult & {
        fieldErrors: Record<string, string[]>;
      };
    } {
  const fieldErrors: Partial<Record<RecordPaymentReceiptFieldName, string>> = {};
  const normalizedAdvertiserId = draft.advertiserId.trim();
  const normalizedAmount = draft.grossAmount.trim();
  const normalizedCurrency = draft.currency.trim().toUpperCase();
  const normalizedPaymentMethod = draft.paymentMethod.trim().toLowerCase();
  const normalizedReference = draft.reference.trim();
  const receivedAtIso = localDateTimeValueToIso(draft.receivedAtLocal);

  if (!isCanonicalUuid(normalizedAdvertiserId)) {
    fieldErrors.advertiserId = "Select an advertiser.";
  }
  if (normalizedAmount.length === 0) {
    fieldErrors.grossAmount = "Enter a gross amount.";
  }
  if (!/^[A-Z]{3}$/.test(normalizedCurrency)) {
    fieldErrors.currency = "Enter a three-letter currency code.";
  }
  if (!receivedAtIso) {
    fieldErrors.receivedAt = "Enter a valid date and time.";
  }
  if (!paymentMethodValues.has(normalizedPaymentMethod)) {
    fieldErrors.paymentMethod = "Select a payment method.";
  }
  if (countUnicodeCodePoints(normalizedReference) > 160) {
    fieldErrors.reference = "Reference must be 160 characters or fewer.";
  }

  if (Object.keys(fieldErrors).length > 0) {
    return {
      ok: false,
      result: clientFailure(
        "Review the payment receipt details.",
        fieldErrors,
      ),
    };
  }

  const canonicalReceivedAt = receivedAtIso as string;

  return {
    ok: true,
    value: {
      canonicalPayload: {
        advertiserId: normalizedAdvertiserId,
        grossAmount: normalizedAmount,
        currency: normalizedCurrency,
        receivedAt: canonicalReceivedAt,
        paymentMethod: normalizedPaymentMethod as RecordPaymentReceiptInput["paymentMethod"],
        reference: normalizedReference.length > 0 ? normalizedReference : null,
      },
      actionPayload: {
        advertiserId: normalizedAdvertiserId,
        grossAmount: draft.grossAmount,
        currency: normalizedCurrency,
        receivedAt: canonicalReceivedAt,
        paymentMethod: normalizedPaymentMethod as RecordPaymentReceiptInput["paymentMethod"],
        reference: normalizedReference.length > 0 ? normalizedReference : null,
      },
    },
  };
}

export function resolveReceiptAttemptOperationId(
  canonicalPayload: Omit<RecordPaymentReceiptInput, "operationId">,
  attemptRecord: ReceiptAttemptRecord | null,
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

export async function performRecordPaymentReceiptOperation({
  draft,
  lock,
  attemptRef,
  submit,
  createOperationId,
  refresh,
  onStart,
  onResult,
}: {
  draft: RecordPaymentReceiptDraft;
  lock: RecordPaymentReceiptOperationLock;
  attemptRef: { current: ReceiptAttemptRecord | null };
  submit: typeof recordPaymentReceipt;
  createOperationId: () => string;
  refresh: () => void;
  onStart?: () => void;
  onResult?: (result: FinancialMutationActionResult) => void;
}): Promise<RecordPaymentReceiptOperationResult> {
  if (lock.current) return { started: false };
  lock.current = true;
  let terminal = false;
  let shouldRefresh = false;
  onStart?.();

  try {
    const validation = validateRecordPaymentReceiptSubmission(draft);
    if (!validation.ok) {
      onResult?.(validation.result);
      return { started: true, result: validation.result, terminal: false, refresh: false };
    }

    const operation = resolveReceiptAttemptOperationId(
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
    const result = interruptedReceiptResult();
    onResult?.(result);
    return { started: true, result, terminal: false, refresh: false };
  } finally {
    if (!terminal) lock.current = false;
  }
}

export function RecordPaymentReceiptForm({
  advertiserOptions,
}: RecordPaymentReceiptFormProps) {
  const router = useRouter();
  const baseId = useId();
  const operationLock = useRef(false);
  const attemptRef = useRef<ReceiptAttemptRecord | null>(null);
  const [advertiserId, setAdvertiserId] = useState("");
  const [grossAmount, setGrossAmount] = useState("");
  const [currency, setCurrency] = useState("");
  const [receivedAtLocal, setReceivedAtLocal] = useState("");
  const [paymentMethod, setPaymentMethod] = useState("");
  const [reference, setReference] = useState("");
  const [state, setState] = useState<RecordPaymentReceiptState>({
    lifecycle: "idle",
    message: "",
    fieldErrors: {},
  });

  const headingId = `${baseId}-heading`;
  const helpId = `${baseId}-help`;
  const statusId = `${baseId}-status`;
  const advertiserHelpId = `${baseId}-advertiser-help`;
  const amountHelpId = `${baseId}-amount-help`;
  const currencyHelpId = `${baseId}-currency-help`;
  const receivedAtHelpId = `${baseId}-received-at-help`;
  const referenceHelpId = `${baseId}-reference-help`;
  const isPending = state.lifecycle === "submitting";
  const isTerminal = state.lifecycle === "terminal";
  const controlsDisabled = isPending || isTerminal || advertiserOptions.length === 0;

  async function onSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    await performRecordPaymentReceiptOperation({
      draft: {
        advertiserId,
        grossAmount,
        currency,
        receivedAtLocal,
        paymentMethod,
        reference,
      },
      lock: operationLock,
      attemptRef,
      submit: recordPaymentReceipt,
      createOperationId: () => crypto.randomUUID(),
      refresh: () => router.refresh(),
      onStart: () => {
        setState({
          lifecycle: "submitting",
          message: "Recording payment receipt...",
          fieldErrors: {},
        });
      },
      onResult: (result) => {
        const fieldErrors = result.ok
          ? {}
          : {
              advertiserId: result.fieldErrors?.advertiserId?.[0],
              grossAmount: result.fieldErrors?.grossAmount?.[0],
              currency: result.fieldErrors?.currency?.[0],
              receivedAt: result.fieldErrors?.receivedAt?.[0],
              paymentMethod: result.fieldErrors?.paymentMethod?.[0],
              reference: result.fieldErrors?.reference?.[0],
            };
        setState({
          lifecycle: result.ok ? "terminal" : "failed",
          message: result.message,
          fieldErrors,
        });
      },
    });
  }

  return (
    <section className="rounded-xl border border-slate-200 bg-slate-50 p-4" aria-labelledby={headingId}>
      <h3 id={headingId} className="text-base font-semibold text-slate-900">
        Record payment receipt
      </h3>
      {advertiserOptions.length === 0 ? (
        <p className="mt-2 text-sm text-slate-600">
          No active advertisers are available for receipt recording.
        </p>
      ) : (
        <form className="mt-4 space-y-4" onSubmit={onSubmit}>
          <p id={helpId} className="text-sm text-slate-600">
            Record an advertiser payment receipt using the authoritative server-side financial workflow.
          </p>
          <label className="grid gap-1 text-sm font-semibold text-slate-900">
            Advertiser
            <select
              value={advertiserId}
              onChange={(event) => setAdvertiserId(event.target.value)}
              disabled={controlsDisabled}
              aria-describedby={state.fieldErrors.advertiserId ? advertiserHelpId : undefined}
              className="rounded-lg border border-slate-300 bg-white px-3 py-2 font-normal text-slate-900 disabled:opacity-60"
            >
              <option value="">Select an advertiser</option>
              {advertiserOptions.map((option) => (
                <option key={option.advertiserId} value={option.advertiserId}>
                  {option.advertiserName}
                </option>
              ))}
            </select>
            <FieldHelp id={advertiserHelpId} message={state.fieldErrors.advertiserId} />
          </label>
          <label className="grid gap-1 text-sm font-semibold text-slate-900">
            Gross amount
            <input
              type="text"
              inputMode="decimal"
              autoComplete="off"
              value={grossAmount}
              onChange={(event) => setGrossAmount(event.target.value)}
              disabled={controlsDisabled}
              aria-describedby={`${amountHelpId}`}
              className="rounded-lg border border-slate-300 bg-white px-3 py-2 font-normal text-slate-900 disabled:opacity-60"
            />
            <FieldHelp id={amountHelpId} message={state.fieldErrors.grossAmount} />
          </label>
          <label className="grid gap-1 text-sm font-semibold text-slate-900">
            Currency
            <input
              type="text"
              autoComplete="off"
              value={currency}
              onChange={(event) => setCurrency(event.target.value)}
              disabled={controlsDisabled}
              aria-describedby={`${currencyHelpId}`}
              className="rounded-lg border border-slate-300 bg-white px-3 py-2 font-normal uppercase text-slate-900 disabled:opacity-60"
            />
            <FieldHelp id={currencyHelpId} message={state.fieldErrors.currency} />
          </label>
          <label className="grid gap-1 text-sm font-semibold text-slate-900">
            Received date and time
            <input
              type="datetime-local"
              value={receivedAtLocal}
              onChange={(event) => setReceivedAtLocal(event.target.value)}
              disabled={controlsDisabled}
              aria-describedby={`${receivedAtHelpId}`}
              className="rounded-lg border border-slate-300 bg-white px-3 py-2 font-normal text-slate-900 disabled:opacity-60"
            />
            <FieldHelp id={receivedAtHelpId} message={state.fieldErrors.receivedAt} />
          </label>
          <label className="grid gap-1 text-sm font-semibold text-slate-900">
            Payment method
            <select
              value={paymentMethod}
              onChange={(event) => setPaymentMethod(event.target.value)}
              disabled={controlsDisabled}
              className="rounded-lg border border-slate-300 bg-white px-3 py-2 font-normal text-slate-900 disabled:opacity-60"
            >
              <option value="">Select a payment method</option>
              {paymentMethodOptions.map((option) => (
                <option key={option.value} value={option.value}>
                  {option.label}
                </option>
              ))}
            </select>
            <FieldHelp message={state.fieldErrors.paymentMethod} />
          </label>
          <label className="grid gap-1 text-sm font-semibold text-slate-900">
            Reference (optional)
            <input
              type="text"
              autoComplete="off"
              maxLength={160}
              value={reference}
              onChange={(event) => setReference(event.target.value)}
              disabled={controlsDisabled}
              aria-describedby={referenceHelpId}
              className="rounded-lg border border-slate-300 bg-white px-3 py-2 font-normal text-slate-900 disabled:opacity-60"
            />
            <p id={referenceHelpId} className="text-xs text-slate-500">
              A client-side length check helps before submission. The server remains authoritative.
            </p>
            {state.fieldErrors.reference && (
              <p role="alert" className="text-sm text-red-700">
                {state.fieldErrors.reference}
              </p>
            )}
          </label>
          <button
            type="submit"
            disabled={controlsDisabled}
            aria-describedby={`${helpId} ${statusId}`}
            className="rounded-lg bg-red-700 px-4 py-2 text-sm font-bold text-white disabled:opacity-60"
          >
            {isPending ? "Recording payment receipt..." : "Record payment receipt"}
          </button>
          <p
            id={statusId}
            role={state.lifecycle === "failed" ? "alert" : "status"}
            aria-live="polite"
            className="min-h-5 text-sm text-slate-700"
          >
            {state.message}
          </p>
        </form>
      )}
    </section>
  );
}

function FieldHelp({ id, message }: { id?: string; message?: string }) {
  if (!message) return id ? <span id={id} className="min-h-5" /> : null;

  return (
    <p id={id} role="alert" className="text-sm text-red-700">
      {message}
    </p>
  );
}

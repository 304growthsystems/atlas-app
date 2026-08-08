"use client";

import { useId, useRef, useState } from "react";
import { useRouter } from "next/navigation";

import {
  submitCampaignToPrinter,
  type SubmitCampaignToPrinterActionResult,
} from "@/app/actions";
import { hasExactOwnDataKeys, isCanonicalUuid } from "@/lib/validation";

export interface SubmitCampaignToPrinterFormProps {
  campaignId: string;
  canSubmit: boolean;
}

type Lifecycle = "idle" | "submitting" | "failed" | "terminal";

type FormState = {
  campaignId: string;
  lifecycle: Lifecycle;
  message: string;
};

type OperationAttempt = {
  canonicalPayloadFingerprint: string;
  operationId: string;
};

type SubmissionMethod =
  | "email"
  | "printer_portal"
  | "secure_file_transfer"
  | "other";

const submissionMethods: Array<{ label: string; value: SubmissionMethod }> = [
  { label: "Email", value: "email" },
  { label: "Printer portal", value: "printer_portal" },
  { label: "Secure file transfer", value: "secure_file_transfer" },
  { label: "Other", value: "other" },
];

const INVALID_CAMPAIGN_ID_MESSAGE =
  "This campaign reference is invalid. Refresh the page and try again.";
const MALFORMED_RESULT_MESSAGE = "Printer submission could not be completed safely.";
const INVALID_INPUT_MESSAGE = "Printer submission information is invalid.";

const successKeys = ["message", "ok", "refreshRecommended", "replayed"] as const;
const failureKeys = ["message", "ok", "refreshRecommended"] as const;

function genericFailure(
  message = MALFORMED_RESULT_MESSAGE,
): SubmitCampaignToPrinterActionResult {
  return {
    ok: false,
    message,
    refreshRecommended: false,
  };
}

function isSafeMessage(value: unknown): value is string {
  return typeof value === "string" && value.trim().length > 0;
}

function isSubmissionMethod(value: string): value is SubmissionMethod {
  return submissionMethods.some((method) => method.value === value);
}

export function validateSubmitCampaignToPrinterActionResult(
  value: unknown,
): SubmitCampaignToPrinterActionResult {
  if (
    hasExactOwnDataKeys(value, successKeys)
    && value.ok === true
    && isSafeMessage(value.message)
    && typeof value.replayed === "boolean"
    && value.refreshRecommended === true
  ) {
    return value as SubmitCampaignToPrinterActionResult;
  }

  if (
    hasExactOwnDataKeys(value, failureKeys)
    && value.ok === false
    && isSafeMessage(value.message)
    && value.refreshRecommended === false
  ) {
    return value as SubmitCampaignToPrinterActionResult;
  }

  return genericFailure();
}

function nextAttempt(
  campaignId: string,
  currentAttempt: OperationAttempt | null,
): OperationAttempt {
  const canonicalPayloadFingerprint = campaignId;

  if (
    currentAttempt
    && currentAttempt.canonicalPayloadFingerprint === canonicalPayloadFingerprint
  ) {
    return currentAttempt;
  }

  return {
    canonicalPayloadFingerprint,
    operationId: crypto.randomUUID(),
  };
}

export function SubmitCampaignToPrinterForm({
  campaignId,
  canSubmit,
}: SubmitCampaignToPrinterFormProps) {
  const router = useRouter();
  const baseId = useId();
  const submissionLock = useRef(false);
  const terminalLock = useRef(false);
  const attemptRef = useRef<OperationAttempt | null>(null);
  const [state, setState] = useState<FormState>({
    campaignId,
    lifecycle: "idle",
    message: "",
  });
  const [printerName, setPrinterName] = useState("");
  const [submissionMethod, setSubmissionMethod] = useState("");
  const [externalReference, setExternalReference] = useState("");

  const visibleState = state.campaignId === campaignId
    ? state
    : { campaignId, lifecycle: "idle", message: "" as const };

  const controlsDisabled =
    !canSubmit
    || visibleState.lifecycle === "submitting"
    || visibleState.lifecycle === "terminal";

  async function handleSubmit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();

    if (attemptRef.current?.canonicalPayloadFingerprint !== campaignId) {
      submissionLock.current = false;
      terminalLock.current = false;
      attemptRef.current = null;
    }

    if (submissionLock.current || terminalLock.current || !canSubmit) {
      return;
    }

    if (!isCanonicalUuid(campaignId)) {
      setState({
        campaignId,
        lifecycle: "failed",
        message: INVALID_CAMPAIGN_ID_MESSAGE,
      });
      return;
    }

    const normalizedPrinterName = printerName.trim();
    if (
      normalizedPrinterName.length === 0
      || !isSubmissionMethod(submissionMethod)
    ) {
      setState({
        campaignId,
        lifecycle: "failed",
        message: INVALID_INPUT_MESSAGE,
      });
      return;
    }

    submissionLock.current = true;

    const attempt = nextAttempt(campaignId, attemptRef.current);
    attemptRef.current = attempt;

    setState({
      campaignId,
      lifecycle: "submitting",
      message: "Submitting campaign to printer...",
    });

    let terminal = false;

    try {
      const rawResult = await submitCampaignToPrinter({
        campaignId,
        operationId: attempt.operationId,
        submissionMethod,
        printerName: normalizedPrinterName,
        externalReference:
          externalReference.trim().length === 0 ? null : externalReference.trim(),
      });
      const result = validateSubmitCampaignToPrinterActionResult(rawResult);
      terminal = result.ok;
      terminalLock.current = terminal;
      setState({
        campaignId,
        lifecycle: terminal ? "terminal" : "failed",
        message: result.message,
      });

      if (result.ok && result.refreshRecommended) {
        try {
          router.refresh();
        } catch {
          // Preserve authoritative success if refresh fails.
        }
      }
    } catch {
      setState({
        campaignId,
        lifecycle: "failed",
        message: MALFORMED_RESULT_MESSAGE,
      });
    } finally {
      if (!terminal) {
        submissionLock.current = false;
      }
    }
  }

  return (
    <section className="rounded-2xl border border-slate-200 bg-slate-50 p-5">
      <h3 id={`${baseId}-heading`} className="text-lg font-bold text-slate-950">
        Submit campaign to printer
      </h3>
      <p className="mt-2 text-sm text-slate-600">
        Record the authoritative printer handoff for this campaign.
      </p>
      <form className="mt-4 grid gap-3 sm:grid-cols-2" onSubmit={handleSubmit}>
        <label className="grid gap-1 text-sm text-slate-800 sm:col-span-2">
          <span className="font-semibold">Printer name</span>
          <input
            value={printerName}
            onChange={(event) => setPrinterName(event.target.value)}
            disabled={controlsDisabled}
            className="rounded-lg border border-slate-300 px-3 py-2"
            name="printerName"
            autoComplete="off"
            required
          />
        </label>
        <label className="grid gap-1 text-sm text-slate-800">
          <span className="font-semibold">Submission method</span>
          <select
            value={submissionMethod}
            onChange={(event) => setSubmissionMethod(event.target.value)}
            disabled={controlsDisabled}
            className="rounded-lg border border-slate-300 px-3 py-2"
            name="submissionMethod"
            required
          >
            <option value="">Select method</option>
            {submissionMethods.map((method) => (
              <option key={method.value} value={method.value}>
                {method.label}
              </option>
            ))}
          </select>
        </label>
        <label className="grid gap-1 text-sm text-slate-800">
          <span className="font-semibold">External printer/job reference</span>
          <input
            value={externalReference}
            onChange={(event) => setExternalReference(event.target.value)}
            disabled={controlsDisabled}
            className="rounded-lg border border-slate-300 px-3 py-2"
            name="externalReference"
            autoComplete="off"
          />
        </label>
        <div className="sm:col-span-2 flex flex-wrap items-center gap-3">
          <button
            type="submit"
            disabled={controlsDisabled}
            className="rounded-lg bg-slate-950 px-3 py-2 text-sm font-bold text-white disabled:cursor-not-allowed disabled:bg-slate-300 disabled:text-slate-600"
          >
            Submit to printer
          </button>
          <p role="status" className="text-sm text-slate-700">
            {visibleState.message}
          </p>
        </div>
      </form>
    </section>
  );
}

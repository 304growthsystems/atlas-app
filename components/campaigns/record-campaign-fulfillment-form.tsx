"use client";

import { useId, useRef, useState, type FormEvent } from "react";
import { useRouter } from "next/navigation";

import { recordCampaignFulfillment } from "@/app/actions";
import {
  hasExactOwnDataKeys,
  isCanonicalUuid,
  recordCampaignFulfillmentSchema,
  type RecordCampaignFulfillmentInput,
} from "@/lib/validation";

export interface RecordCampaignFulfillmentFormProps {
  campaignId: string;
  plannedPublicationDate?: string;
  plannedQuantity?: number;
}

type Lifecycle = "idle" | "submitting" | "failed" | "terminal";
type FulfillmentField =
  | "fulfillmentKind"
  | "occurredAt"
  | "actualQuantity"
  | "confirmationSource"
  | "evidenceReference"
  | "discrepancyNote";
type FormState = {
  campaignId: string;
  lifecycle: Lifecycle;
  message: string;
  fieldErrors: Partial<Record<FulfillmentField, string>>;
};
type OperationAttempt = { campaignId: string; operationId: string };
type CloseoutActionResult =
  | { ok: true; message: string; replayed: boolean; refreshRecommended: true }
  | { ok: false; message: string; refreshRecommended: false };

const successKeys = ["message", "ok", "refreshRecommended", "replayed"] as const;
const failureKeys = ["message", "ok", "refreshRecommended"] as const;
const GENERIC_FAILURE = "Campaign fulfillment could not be recorded safely.";
const INVALID_CAMPAIGN =
  "This campaign reference is invalid. Refresh the page and try again.";
const VALIDATION_OPERATION_ID = "00000000-0000-4000-8000-000000000000";

function safeMessage(value: unknown): value is string {
  return typeof value === "string" && value.trim().length > 0;
}

function validateActionResult(value: unknown): CloseoutActionResult {
  if (
    hasExactOwnDataKeys(value, successKeys)
    && value.ok === true
    && safeMessage(value.message)
    && typeof value.replayed === "boolean"
    && value.refreshRecommended === true
  ) return value as CloseoutActionResult;

  if (
    hasExactOwnDataKeys(value, failureKeys)
    && value.ok === false
    && safeMessage(value.message)
    && value.refreshRecommended === false
  ) return value as CloseoutActionResult;

  return { ok: false, message: GENERIC_FAILURE, refreshRecommended: false };
}

function localDateTimeToIso(value: string): string | null {
  const match = value.match(
    /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::(\d{2})(?:\.(\d{1,3}))?)?$/,
  );
  if (!match) return null;

  const [, year, month, day, hour, minute, second = "00", millisecond = "0"] = match;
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
  ) return null;

  return parsed.toISOString();
}

function fieldErrors(
  issues: ReadonlyArray<{ path: PropertyKey[]; message: string }>,
): Partial<Record<FulfillmentField, string>> {
  const errors: Partial<Record<FulfillmentField, string>> = {};
  for (const issue of issues) {
    const field = issue.path[0];
    if (typeof field === "string" && !(field in errors)) {
      errors[field as FulfillmentField] = issue.message;
    }
  }
  return errors;
}

function ErrorMessage({ id, message }: { id: string; message?: string }) {
  if (!message) return null;
  return <p id={id} role="alert" className="text-sm text-red-700">{message}</p>;
}

export function RecordCampaignFulfillmentForm({
  campaignId,
  plannedPublicationDate,
  plannedQuantity,
}: RecordCampaignFulfillmentFormProps) {
  const router = useRouter();
  const baseId = useId();
  const submissionLock = useRef(false);
  const terminalLock = useRef(false);
  const attemptRef = useRef<OperationAttempt | null>(null);
  const [state, setState] = useState<FormState>({
    campaignId,
    lifecycle: "idle",
    message: "",
    fieldErrors: {},
  });
  const [fulfillmentKind, setFulfillmentKind] = useState("");
  const [occurredAt, setOccurredAt] = useState("");
  const [actualQuantity, setActualQuantity] = useState("");
  const [confirmationSource, setConfirmationSource] = useState("");
  const [evidenceReference, setEvidenceReference] = useState("");
  const [discrepancyNote, setDiscrepancyNote] = useState("");

  const visibleState: FormState = state.campaignId === campaignId
    ? state
    : { campaignId, lifecycle: "idle", message: "", fieldErrors: {} };
  const controlsDisabled = visibleState.lifecycle === "submitting"
    || visibleState.lifecycle === "terminal";
  const statusId = `${baseId}-status`;

  async function handleSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();

    if (attemptRef.current?.campaignId !== campaignId) {
      submissionLock.current = false;
      terminalLock.current = false;
      attemptRef.current = null;
    }
    if (submissionLock.current || terminalLock.current) return;

    if (!isCanonicalUuid(campaignId)) {
      setState({ campaignId, lifecycle: "failed", message: INVALID_CAMPAIGN, fieldErrors: {} });
      return;
    }

    const occurredAtIso = localDateTimeToIso(occurredAt);
    const parsed = recordCampaignFulfillmentSchema.safeParse({
      campaignId,
      operationId: attemptRef.current?.operationId ?? VALIDATION_OPERATION_ID,
      fulfillmentKind,
      occurredAt: occurredAtIso ?? occurredAt,
      actualQuantity,
      confirmationSource,
      evidenceReference,
      discrepancyNote,
    });
    if (!parsed.success) {
      setState({
        campaignId,
        lifecycle: "failed",
        message: "Review the highlighted fulfillment details.",
        fieldErrors: fieldErrors(parsed.error.issues),
      });
      return;
    }

    const differsFromPlan = (
      plannedPublicationDate !== undefined
      && occurredAt.slice(0, 10) !== plannedPublicationDate
    ) || (
      plannedQuantity !== undefined
      && parsed.data.actualQuantity !== null
      && parsed.data.actualQuantity !== plannedQuantity
    );
    if (differsFromPlan && parsed.data.discrepancyNote === null) {
      setState({
        campaignId,
        lifecycle: "failed",
        message: "Explain the difference from the planned date or quantity.",
        fieldErrors: {
          discrepancyNote: "A discrepancy note is required when actual fulfillment differs from the plan.",
        },
      });
      return;
    }

    const operationId = attemptRef.current?.operationId ?? crypto.randomUUID();
    const actionPayload = { ...parsed.data, operationId };
    attemptRef.current ??= { campaignId, operationId };
    submissionLock.current = true;
    setState({
      campaignId,
      lifecycle: "submitting",
      message: "Recording mailing or publication evidence...",
      fieldErrors: {},
    });

    let terminal = false;
    try {
      const result = validateActionResult(
        await recordCampaignFulfillment(
          actionPayload as RecordCampaignFulfillmentInput,
        ),
      );
      terminal = result.ok;
      terminalLock.current = terminal;
      setState({
        campaignId,
        lifecycle: terminal ? "terminal" : "failed",
        message: result.message,
        fieldErrors: {},
      });
      if (result.ok && result.refreshRecommended) {
        try {
          router.refresh();
        } catch {
          // Preserve authoritative success if refresh fails.
        }
      }
    } catch {
      setState({ campaignId, lifecycle: "failed", message: GENERIC_FAILURE, fieldErrors: {} });
    } finally {
      if (!terminal) submissionLock.current = false;
    }
  }

  return (
    <section
      role="group"
      aria-labelledby={`${baseId}-heading`}
      className="rounded-2xl border border-slate-200 bg-slate-50 p-5"
    >
      <h3 id={`${baseId}-heading`} className="text-lg font-bold text-slate-950">
        Record mailing or publication
      </h3>
      <p className="mt-2 text-sm text-slate-600">
        Record the real-world fulfillment evidence. Do not include passwords,
        access links, credentials, or other sensitive information.
      </p>
      {(plannedPublicationDate || plannedQuantity !== undefined) && (
        <p className="mt-2 text-sm text-slate-600">
          {plannedPublicationDate && <>Planned date: {plannedPublicationDate}.</>}
          {plannedPublicationDate && plannedQuantity !== undefined && " "}
          {plannedQuantity !== undefined && (
            <>Planned quantity: {plannedQuantity.toLocaleString("en-US")}.</>
          )}
        </p>
      )}
      <form className="mt-4 grid gap-4 sm:grid-cols-2" onSubmit={handleSubmit} noValidate>
        <label className="grid gap-1 text-sm font-semibold text-slate-900">
          Fulfillment type
          <select
            value={fulfillmentKind}
            onChange={(event) => setFulfillmentKind(event.target.value)}
            disabled={controlsDisabled}
            aria-invalid={Boolean(visibleState.fieldErrors.fulfillmentKind)}
            aria-describedby={`${baseId}-kind-error`}
            className="rounded-lg border border-slate-300 bg-white px-3 py-2 font-normal"
          >
            <option value="">Select fulfillment type</option>
            <option value="mailed">Mailed</option>
            <option value="published">Published</option>
          </select>
          <ErrorMessage id={`${baseId}-kind-error`} message={visibleState.fieldErrors.fulfillmentKind} />
        </label>
        <label className="grid gap-1 text-sm font-semibold text-slate-900">
          Actual fulfillment date and time
          <input
            type="datetime-local"
            step={1}
            value={occurredAt}
            onChange={(event) => setOccurredAt(event.target.value)}
            disabled={controlsDisabled}
            aria-invalid={Boolean(visibleState.fieldErrors.occurredAt)}
            aria-describedby={`${baseId}-occurred-error`}
            className="rounded-lg border border-slate-300 bg-white px-3 py-2 font-normal"
          />
          <ErrorMessage id={`${baseId}-occurred-error`} message={visibleState.fieldErrors.occurredAt} />
        </label>
        <label className="grid gap-1 text-sm font-semibold text-slate-900">
          Actual quantity (optional)
          <input
            type="number"
            min={1}
            max={10_000_000}
            step={1}
            value={actualQuantity}
            onChange={(event) => setActualQuantity(event.target.value)}
            disabled={controlsDisabled}
            aria-invalid={Boolean(visibleState.fieldErrors.actualQuantity)}
            aria-describedby={`${baseId}-quantity-error`}
            className="rounded-lg border border-slate-300 bg-white px-3 py-2 font-normal"
          />
          <ErrorMessage id={`${baseId}-quantity-error`} message={visibleState.fieldErrors.actualQuantity} />
        </label>
        <label className="grid gap-1 text-sm font-semibold text-slate-900">
          Confirmation source
          <input
            type="text"
            autoComplete="off"
            value={confirmationSource}
            onChange={(event) => setConfirmationSource(event.target.value)}
            disabled={controlsDisabled}
            aria-invalid={Boolean(visibleState.fieldErrors.confirmationSource)}
            aria-describedby={`${baseId}-source-error`}
            className="rounded-lg border border-slate-300 bg-white px-3 py-2 font-normal"
          />
          <ErrorMessage id={`${baseId}-source-error`} message={visibleState.fieldErrors.confirmationSource} />
        </label>
        <label className="grid gap-1 text-sm font-semibold text-slate-900 sm:col-span-2">
          Evidence reference
          <input
            type="text"
            autoComplete="off"
            value={evidenceReference}
            onChange={(event) => setEvidenceReference(event.target.value)}
            disabled={controlsDisabled}
            aria-invalid={Boolean(visibleState.fieldErrors.evidenceReference)}
            aria-describedby={`${baseId}-evidence-help ${baseId}-evidence-error`}
            className="rounded-lg border border-slate-300 bg-white px-3 py-2 font-normal"
          />
          <p id={`${baseId}-evidence-help`} className="text-xs font-normal text-slate-500">
            Enter a non-sensitive confirmation or publication reference, not a URL or credential.
          </p>
          <ErrorMessage id={`${baseId}-evidence-error`} message={visibleState.fieldErrors.evidenceReference} />
        </label>
        <label className="grid gap-1 text-sm font-semibold text-slate-900 sm:col-span-2">
          Schedule or quantity discrepancy note
          <textarea
            rows={4}
            value={discrepancyNote}
            onChange={(event) => setDiscrepancyNote(event.target.value)}
            disabled={controlsDisabled}
            aria-invalid={Boolean(visibleState.fieldErrors.discrepancyNote)}
            aria-describedby={`${baseId}-note-help ${baseId}-note-error`}
            className="rounded-lg border border-slate-300 bg-white px-3 py-2 font-normal"
          />
          <p id={`${baseId}-note-help`} className="text-xs font-normal text-slate-500">
            Explain any difference from the planned date or quantity.
          </p>
          <ErrorMessage id={`${baseId}-note-error`} message={visibleState.fieldErrors.discrepancyNote} />
        </label>
        <div className="flex flex-wrap items-center gap-3 sm:col-span-2">
          <button
            type="submit"
            disabled={controlsDisabled}
            aria-describedby={statusId}
            className="rounded-lg bg-slate-950 px-3 py-2 text-sm font-bold text-white disabled:cursor-not-allowed disabled:bg-slate-300 disabled:text-slate-600"
          >
            Record fulfillment evidence
          </button>
          <p id={statusId} role="status" className="text-sm text-slate-700">
            {visibleState.message}
          </p>
        </div>
      </form>
    </section>
  );
}

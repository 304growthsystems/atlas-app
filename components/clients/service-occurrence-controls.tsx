"use client";

import { useEffect, useRef, useState } from "react";
import { useRouter } from "next/navigation";

import {
  materializeServiceObligationOccurrencesAction,
  satisfyServiceObligationOccurrenceAction,
  waiveServiceObligationOccurrenceAction,
} from "@/app/service-obligation-occurrence-actions";

type Attempt = { fingerprint: string; operationId: string };
type State = { pending: boolean; terminal: boolean; success: boolean; message: string };

const primaryButton = "rounded-lg bg-red-700 px-3 py-2 text-sm font-bold text-white disabled:cursor-not-allowed disabled:opacity-50";
const secondaryButton = "rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm font-bold text-slate-800 disabled:cursor-not-allowed disabled:opacity-50";
const inputClass = "w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm text-slate-950 disabled:bg-slate-100";

const ERRORS: Record<string, string> = {
  NOT_AUTHORIZED: "You are not authorized to manage this occurrence.",
  SERVICE_OCCURRENCE_NOT_FOUND: "This occurrence is no longer available.",
  SERVICE_OCCURRENCE_INVALID_INPUT: "Review the occurrence information and try again.",
  SERVICE_OCCURRENCE_INVALID_STATE: "This occurrence is no longer open.",
  SERVICE_OCCURRENCE_OPERATION_CONFLICT: "This request conflicts with an earlier attempt. Review it and try again.",
  ORGANIZATION_TIMEZONE_INVALID: "The organization timezone must be corrected before materialization.",
};

function errorMessage(value: unknown): string {
  if (value && typeof value === "object" && "ok" in value
    && value.ok === false && "code" in value && typeof value.code === "string") {
    return ERRORS[value.code] ?? "The occurrence request could not be completed. Please try again.";
  }
  return "The occurrence result could not be verified. Please try again.";
}

function initialState(): State {
  return { pending: false, terminal: false, success: false, message: "" };
}

export function MaterializeServiceOccurrencesControl({ serviceObligationId }: {
  serviceObligationId: string;
}) {
  const router = useRouter();
  const lock = useRef(false);
  const attempt = useRef<Attempt | null>(null);
  const [state, setState] = useState<State>(initialState);

  useEffect(() => {
    if (!state.success || state.terminal || !state.message) return;
    const timeout = window.setTimeout(() => setState(initialState()), 5000);
    return () => window.clearTimeout(timeout);
  }, [state.message, state.success, state.terminal]);

  async function materialize() {
    if (lock.current) return;
    lock.current = true;
    setState({ pending: true, terminal: false, success: false, message: "Materializing..." });
    const fingerprint = JSON.stringify({ serviceObligationId, limit: 100 });
    if (!attempt.current || attempt.current.fingerprint !== fingerprint) {
      attempt.current = { fingerprint, operationId: crypto.randomUUID() };
    }
    try {
      const result = await materializeServiceObligationOccurrencesAction({
        operationId: attempt.current.operationId,
        serviceObligationId,
        limit: 100,
      });
      if (result && result.ok === true
        && result.materialization
        && Number.isSafeInteger(result.materialization.createdCount)
        && result.materialization.createdCount >= 0
        && typeof result.materialization.hasMore === "boolean") {
        const count = result.materialization.createdCount;
        const remaining = result.materialization.hasMore
          ? " More eligible occurrences remain; run materialization again when ready."
          : " No additional eligible occurrences remain.";
        setState({
          pending: false,
          terminal: false,
          success: true,
          message: count === 0
            ? `No occurrences were created.${remaining}`
            : `${count} occurrence${count === 1 ? "" : "s"} created.${remaining}`,
        });
        attempt.current = null;
        router.refresh();
      } else {
        setState({ pending: false, terminal: false, success: false, message: errorMessage(result) });
      }
    } catch {
      setState({ pending: false, terminal: false, success: false, message: "The occurrence request could not be completed. Please try again." });
    } finally {
      lock.current = false;
    }
  }

  return (
    <div className="flex min-w-0 flex-col items-start gap-2 sm:items-end">
      <p className="max-w-xl text-sm text-slate-600 sm:text-right">
        Creates only currently eligible occurrences when you choose this action.
      </p>
      <button className={secondaryButton} disabled={state.pending} onClick={() => { void materialize(); }}>
        {state.pending ? "Materializing..." : "Materialize due occurrences"}
      </button>
      {state.message ? <p role={state.success ? "status" : "alert"} aria-live="polite" className="max-w-xl text-sm text-slate-700">{state.message}</p> : null}
    </div>
  );
}

export function ServiceOccurrenceResolutionControls({ occurrenceId }: {
  occurrenceId: string;
}) {
  const router = useRouter();
  const lock = useRef(false);
  const terminal = useRef(false);
  const attempt = useRef<Attempt | null>(null);
  const [state, setState] = useState<State>(initialState);

  async function resolve(kind: "satisfy" | "waive", rawSummary: string) {
    if (lock.current || terminal.current) return;
    const summary = rawSummary.normalize("NFKC").trim();
    if (summary.length < 1 || [...summary].length > 1000 || /[<>\u0000-\u001f\u007f-\u009f]/u.test(summary)) {
      setState({ pending: false, terminal: false, success: false, message: kind === "waive" ? "Enter a waiver reason." : "Enter a completion summary." });
      return;
    }
    lock.current = true;
    setState({ pending: true, terminal: false, success: false, message: kind === "waive" ? "Waiving occurrence..." : "Satisfying occurrence..." });
    const payload = { occurrenceId, summary };
    const fingerprint = JSON.stringify({ kind, ...payload });
    if (!attempt.current || attempt.current.fingerprint !== fingerprint) {
      attempt.current = { fingerprint, operationId: crypto.randomUUID() };
    }
    try {
      const action = kind === "waive"
        ? waiveServiceObligationOccurrenceAction
        : satisfyServiceObligationOccurrenceAction;
      const result = await action({ operationId: attempt.current.operationId, ...payload });
      if (result && result.ok === true && result.resolution
        && result.resolution.status === (kind === "waive" ? "waived" : "satisfied")) {
        terminal.current = true;
        setState({ pending: false, terminal: true, success: true, message: kind === "waive" ? "Occurrence waived." : "Occurrence satisfied." });
        router.refresh();
      } else {
        setState({ pending: false, terminal: false, success: false, message: errorMessage(result) });
      }
    } catch {
      setState({ pending: false, terminal: false, success: false, message: "The occurrence request could not be completed. Please try again." });
    } finally {
      lock.current = false;
    }
  }

  const disabled = state.pending || state.terminal;
  return (
    <div className="grid min-w-0 w-full max-w-xl gap-2">
      <details className="rounded-lg border border-slate-200 bg-slate-50 p-3">
        <summary className="cursor-pointer text-sm font-bold">Satisfy occurrence</summary>
        <form className="mt-3 grid gap-2" onSubmit={(event) => {
          event.preventDefault();
          void resolve("satisfy", String(new FormData(event.currentTarget).get("summary") ?? ""));
        }} noValidate>
          <label className="grid gap-1 text-sm font-semibold">Completion summary
            <textarea className={inputClass} name="summary" required maxLength={1000} rows={2} disabled={disabled} />
          </label>
          <button className={primaryButton} disabled={disabled}>Confirm satisfied</button>
        </form>
      </details>
      <details className="rounded-lg border border-slate-200 bg-slate-50 p-3">
        <summary className="cursor-pointer text-sm font-bold">Waive occurrence</summary>
        <form className="mt-3 grid gap-2" onSubmit={(event) => {
          event.preventDefault();
          void resolve("waive", String(new FormData(event.currentTarget).get("reason") ?? ""));
        }} noValidate>
          <label className="grid gap-1 text-sm font-semibold">Waiver reason
            <textarea className={inputClass} name="reason" required maxLength={1000} rows={2} disabled={disabled} />
          </label>
          <button className={secondaryButton} disabled={disabled}>Confirm waiver</button>
        </form>
      </details>
      {state.message ? <p role={state.success ? "status" : "alert"} aria-live="polite" className="text-sm text-slate-700">{state.message}</p> : null}
    </div>
  );
}

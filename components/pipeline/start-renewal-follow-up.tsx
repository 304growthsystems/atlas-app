"use client";

import { useId, useRef, useState, type FormEvent } from "react";
import { useRouter } from "next/navigation";

import { createCampaignRenewalOpportunity } from "@/app/actions";
import { hasExactOwnDataKeys, isCanonicalUuid } from "@/lib/validation";

export type StartRenewalFollowUpProps = {
  candidateKey: string;
  advertiserName: string;
  sourceCampaignName: string;
};

type ActionResult =
  | { ok: true; message: string; replayed: boolean; refreshRecommended: true }
  | { ok: false; message: string; refreshRecommended: false };
type Lifecycle = "idle" | "submitting" | "failed" | "terminal";
type FormState = { candidateKey: string; lifecycle: Lifecycle; message: string };
type Attempt = { fingerprint: string; operationId: string };

const successKeys = ["message", "ok", "refreshRecommended", "replayed"] as const;
const failureKeys = ["message", "ok", "refreshRecommended"] as const;
const candidateKeyPattern = /^ccn1_[0-9a-f]{64}$/;
const canonicalDatePattern = /^(\d{4})-(\d{2})-(\d{2})$/;
const genericFailure = "Renewal follow-up could not be started safely.";
const invalidRequest = "Choose a valid follow-up date.";

function canonicalDate(value: string): boolean {
  const match = canonicalDatePattern.exec(value);
  if (!match) return false;
  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  const date = new Date(0);
  date.setUTCFullYear(year, month - 1, day);
  date.setUTCHours(0, 0, 0, 0);
  return year >= 1
    && date.getUTCFullYear() === year
    && date.getUTCMonth() === month - 1
    && date.getUTCDate() === day;
}

function safeMessage(value: unknown): value is string {
  return typeof value === "string" && value.trim().length > 0 && [...value].length <= 240;
}

function validateResult(value: unknown): ActionResult {
  if (hasExactOwnDataKeys(value, successKeys)
    && value.ok === true
    && safeMessage(value.message)
    && typeof value.replayed === "boolean"
    && value.refreshRecommended === true) {
    return value as ActionResult;
  }
  if (hasExactOwnDataKeys(value, failureKeys)
    && value.ok === false
    && safeMessage(value.message)
    && value.refreshRecommended === false) {
    return value as ActionResult;
  }
  return { ok: false, message: genericFailure, refreshRecommended: false };
}

export function StartRenewalFollowUp({
  candidateKey,
  advertiserName,
  sourceCampaignName,
}: StartRenewalFollowUpProps) {
  const router = useRouter();
  const baseId = useId();
  const submissionLock = useRef(false);
  const terminalLock = useRef(false);
  const attemptRef = useRef<Attempt | null>(null);
  const [state, setState] = useState<FormState>({
    candidateKey,
    lifecycle: "idle",
    message: "",
  });
  const visibleState = state.candidateKey === candidateKey
    ? state
    : { candidateKey, lifecycle: "idle", message: "" } as const;
  const disabled = visibleState.lifecycle === "submitting"
    || visibleState.lifecycle === "terminal";
  const inputId = `${baseId}-follow-up`;
  const statusId = `${baseId}-status`;

  function handleDateChange() {
    if (visibleState.lifecycle === "submitting" || visibleState.lifecycle === "terminal") {
      return;
    }
    attemptRef.current = null;
    submissionLock.current = false;
    setState({ candidateKey, lifecycle: "idle", message: "" });
  }

  async function handleSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (state.candidateKey !== candidateKey) {
      submissionLock.current = false;
      terminalLock.current = false;
      attemptRef.current = null;
    }
    if (submissionLock.current || terminalLock.current) return;

    const formData = new FormData(event.currentTarget);
    const nextFollowUpOn = formData.get("nextFollowUpOn");
    if (!candidateKeyPattern.test(candidateKey)
      || typeof nextFollowUpOn !== "string"
      || !canonicalDate(nextFollowUpOn)) {
      setState({ candidateKey, lifecycle: "failed", message: invalidRequest });
      return;
    }

    const fingerprint = `${candidateKey}:${nextFollowUpOn}`;
    const operationId = attemptRef.current?.fingerprint === fingerprint
      ? attemptRef.current.operationId
      : crypto.randomUUID();
    if (!isCanonicalUuid(operationId)) {
      setState({ candidateKey, lifecycle: "failed", message: genericFailure });
      return;
    }
    attemptRef.current = { fingerprint, operationId };
    submissionLock.current = true;
    setState({
      candidateKey,
      lifecycle: "submitting",
      message: "Starting renewal follow-up...",
    });

    let terminal = false;
    try {
      const result = validateResult(await createCampaignRenewalOpportunity({
        candidateKey,
        operationId,
        nextFollowUpOn,
      }));
      terminal = result.ok;
      terminalLock.current = terminal;
      setState({
        candidateKey,
        lifecycle: terminal ? "terminal" : "failed",
        message: result.message,
      });
      if (result.ok && result.refreshRecommended) {
        try {
          router.refresh();
        } catch {
          // The authoritative success remains terminal even if refresh fails.
        }
      }
    } catch {
      setState({ candidateKey, lifecycle: "failed", message: genericFailure });
    } finally {
      if (!terminal) submissionLock.current = false;
    }
  }

  return (
    <form className="mt-4 border-t border-slate-200 pt-4" onSubmit={handleSubmit}>
      <label htmlFor={inputId} className="block text-sm font-bold text-slate-900">
        Next follow-up date
      </label>
      <p className="mt-1 text-sm text-slate-600">
        Start a new renewal Opportunity for {advertiserName} after {sourceCampaignName}.
      </p>
      <div className="mt-3 flex flex-col gap-3 sm:flex-row sm:items-end">
        <input
          id={inputId}
          name="nextFollowUpOn"
          type="date"
          required
          disabled={disabled}
          onChange={handleDateChange}
          aria-describedby={statusId}
          className="min-h-10 rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm text-slate-950 disabled:bg-slate-100"
        />
        <button
          type="submit"
          disabled={disabled}
          className="min-h-10 rounded-lg bg-red-700 px-4 py-2 text-sm font-bold text-white disabled:cursor-not-allowed disabled:bg-slate-300 disabled:text-slate-600"
        >
          Start renewal follow-up
        </button>
      </div>
      <p id={statusId} role="status" className="mt-2 min-h-5 text-sm font-semibold text-slate-700">
        {visibleState.message}
      </p>
    </form>
  );
}

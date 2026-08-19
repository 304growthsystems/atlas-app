"use client";

import { useId, useRef, useState, type FormEvent } from "react";
import { useRouter } from "next/navigation";

import { completeCampaignCloseout } from "@/app/actions";
import {
  completeCampaignCloseoutSchema,
  hasExactOwnDataKeys,
  isCanonicalUuid,
} from "@/lib/validation";

export interface CompleteCampaignCloseoutFormProps {
  campaignId: string;
  confirmedPlacementCount?: number;
}

type Lifecycle = "idle" | "submitting" | "failed" | "terminal";
type FormState = { campaignId: string; lifecycle: Lifecycle; message: string };
type OperationAttempt = { campaignId: string; operationId: string };
type CloseoutActionResult =
  | { ok: true; message: string; replayed: boolean; refreshRecommended: true }
  | { ok: false; message: string; refreshRecommended: false };

const successKeys = ["message", "ok", "refreshRecommended", "replayed"] as const;
const failureKeys = ["message", "ok", "refreshRecommended"] as const;
const GENERIC_FAILURE = "Campaign closeout could not be completed safely.";
const INVALID_CAMPAIGN =
  "This campaign reference is invalid. Refresh the page and try again.";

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

export function CompleteCampaignCloseoutForm({
  campaignId,
  confirmedPlacementCount,
}: CompleteCampaignCloseoutFormProps) {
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

  const visibleState = state.campaignId === campaignId
    ? state
    : { campaignId, lifecycle: "idle", message: "" } as const;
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
      setState({ campaignId, lifecycle: "failed", message: INVALID_CAMPAIGN });
      return;
    }

    const operationId = attemptRef.current?.operationId ?? crypto.randomUUID();
    const parsed = completeCampaignCloseoutSchema.safeParse({ campaignId, operationId });
    if (!parsed.success) {
      setState({ campaignId, lifecycle: "failed", message: INVALID_CAMPAIGN });
      return;
    }

    attemptRef.current ??= { campaignId, operationId };
    submissionLock.current = true;
    setState({
      campaignId,
      lifecycle: "submitting",
      message: "Completing campaign closeout...",
    });

    let terminal = false;
    try {
      const result = validateActionResult(await completeCampaignCloseout(parsed.data));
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
      setState({ campaignId, lifecycle: "failed", message: GENERIC_FAILURE });
    } finally {
      if (!terminal) submissionLock.current = false;
    }
  }

  return (
    <section
      role="group"
      aria-labelledby={`${baseId}-heading`}
      aria-describedby={`${baseId}-helper`}
      className="rounded-2xl border border-slate-200 bg-slate-50 p-5"
    >
      <h3 id={`${baseId}-heading`} className="text-lg font-bold text-slate-950">
        Complete campaign closeout
      </h3>
      <p id={`${baseId}-helper`} className="mt-2 text-sm text-slate-600">
        Confirm that fulfillment evidence and the authoritative closeout checks
        have been reviewed. Prior production evidence remains immutable.
        {confirmedPlacementCount !== undefined && (
          <> This will close {confirmedPlacementCount.toLocaleString("en-US")} confirmed placement{confirmedPlacementCount === 1 ? "" : "s"}.</>
        )}
      </p>
      <form className="mt-4 flex flex-wrap items-center gap-3" onSubmit={handleSubmit}>
        <button
          type="submit"
          disabled={controlsDisabled}
          aria-describedby={statusId}
          className="rounded-lg bg-slate-950 px-3 py-2 text-sm font-bold text-white disabled:cursor-not-allowed disabled:bg-slate-300 disabled:text-slate-600"
        >
          Complete campaign
        </button>
        <p id={statusId} role="status" className="text-sm text-slate-700">
          {visibleState.message}
        </p>
      </form>
    </section>
  );
}

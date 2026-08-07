"use client";

import { useId, useRef, useState } from "react";
import { useRouter } from "next/navigation";

import {
  releaseCampaignToReadyForPrint,
  type CampaignProductionReleaseActionResult,
} from "@/app/actions";
import { isCanonicalUuid } from "@/lib/validation";

export interface ReleaseCampaignToReadyForPrintFormProps {
  campaignId: string;
  campaignName: string;
}

type ReleaseLifecycle = "idle" | "submitting" | "failed" | "terminal";

type ReleaseState = {
  campaignId: string;
  lifecycle: ReleaseLifecycle;
  message: string;
};

type OperationAttempt = {
  canonicalPayloadFingerprint: string;
  operationId: string;
};

const GENERIC_RELEASE_FAILURE =
  "The campaign release could not be completed safely.";
const INVALID_CAMPAIGN_ID_MESSAGE =
  "This campaign reference is invalid. Refresh the page and try again.";
const successKeys = [
  "message",
  "ok",
  "refreshRecommended",
  "replayed",
] as const;
const failureKeys = [
  "message",
  "ok",
  "refreshRecommended",
] as const;

function genericFailure(
  message = GENERIC_RELEASE_FAILURE,
): CampaignProductionReleaseActionResult {
  return {
    ok: false,
    message,
    refreshRecommended: false,
  };
}

function isSafeMessage(value: unknown): value is string {
  return typeof value === "string" && value.trim().length > 0;
}

function hasExactOwnDataProperties(
  value: object,
  expectedKeys: readonly string[],
): value is Record<string, unknown> {
  if (Array.isArray(value)) return false;

  const prototype = Object.getPrototypeOf(value);
  if (prototype !== Object.prototype && prototype !== null) return false;

  const ownKeys = Reflect.ownKeys(value);
  const sortedExpectedKeys = [...expectedKeys].sort();
  if (
    ownKeys.length !== expectedKeys.length
    || ownKeys.some(
      (key) => typeof key !== "string" || !expectedKeys.includes(key),
    )
  ) {
    return false;
  }

  const descriptors = Object.getOwnPropertyDescriptors(value);
  const sortedOwnKeys = Object.keys(descriptors).sort();
  if (
    sortedOwnKeys.length !== sortedExpectedKeys.length
    || sortedOwnKeys.some((key, index) => key !== sortedExpectedKeys[index])
  ) {
    return false;
  }

  return expectedKeys.every((key) => {
    const descriptor = descriptors[key];
    return descriptor !== undefined
      && "value" in descriptor
      && descriptor.enumerable
      && typeof descriptor.get === "undefined"
      && typeof descriptor.set === "undefined";
  });
}

export function validateCampaignProductionReleaseActionResult(
  value: unknown,
): CampaignProductionReleaseActionResult {
  if (!value || typeof value !== "object") return genericFailure();

  if (hasExactOwnDataProperties(value, successKeys) && value.ok === true) {
    if (
      isSafeMessage(value.message)
      && typeof value.replayed === "boolean"
      && value.refreshRecommended === true
    ) {
      return value as CampaignProductionReleaseActionResult;
    }

    return genericFailure();
  }

  if (hasExactOwnDataProperties(value, failureKeys) && value.ok === false) {
    if (
      isSafeMessage(value.message)
      && value.refreshRecommended === false
    ) {
      return value as CampaignProductionReleaseActionResult;
    }

    return genericFailure();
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

export function ReleaseCampaignToReadyForPrintForm({
  campaignId,
  campaignName,
}: ReleaseCampaignToReadyForPrintFormProps) {
  const router = useRouter();
  const baseId = useId();
  const submissionLock = useRef(false);
  const terminalLock = useRef(false);
  const attemptRef = useRef<OperationAttempt | null>(null);
  const [state, setState] = useState<ReleaseState>({
    campaignId,
    lifecycle: "idle",
    message: "",
  });

  const visibleState = state.campaignId === campaignId
    ? state
    : { campaignId, lifecycle: "idle", message: "" as const };

  const headingId = `${baseId}-heading`;
  const helperId = `${baseId}-helper`;
  const statusId = `${baseId}-status`;
  const controlsDisabled =
    visibleState.lifecycle === "submitting"
    || visibleState.lifecycle === "terminal";

  async function handleSubmit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();

    if (attemptRef.current?.canonicalPayloadFingerprint !== campaignId) {
      submissionLock.current = false;
      terminalLock.current = false;
      attemptRef.current = null;
    }

    if (submissionLock.current || terminalLock.current) return;

    submissionLock.current = true;

    if (!isCanonicalUuid(campaignId)) {
      setState({
        campaignId,
        lifecycle: "failed",
        message: INVALID_CAMPAIGN_ID_MESSAGE,
      });
      submissionLock.current = false;
      return;
    }

    const attempt = nextAttempt(campaignId, attemptRef.current);
    attemptRef.current = attempt;
    setState({
      campaignId,
      lifecycle: "submitting",
      message: "Releasing campaign to production...",
    });

    let terminal = false;

    try {
      const rawResult = await releaseCampaignToReadyForPrint({
        campaignId,
        operationId: attempt.operationId,
      });
      const result = validateCampaignProductionReleaseActionResult(rawResult);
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
          // Keep the authoritative success visible even when refresh fails.
        }
      }
    } catch {
      setState({
        campaignId,
        lifecycle: "failed",
        message: GENERIC_RELEASE_FAILURE,
      });
    } finally {
      if (!terminal) {
        submissionLock.current = false;
      }
    }
  }

  return (
    <section
      role="group"
      aria-labelledby={headingId}
      aria-describedby={helperId}
      className="rounded-2xl border border-slate-200 bg-slate-50 p-5"
    >
      <h3 id={headingId} className="text-lg font-bold text-slate-950">
        Release {campaignName} to production
      </h3>
      <p id={helperId} className="mt-2 text-sm text-slate-600">
        This will mark the campaign ready for print, rely on authoritative
        server-side readiness checks, and preserve immutable release evidence.
      </p>
      <form className="mt-4 flex flex-wrap items-center gap-3" onSubmit={handleSubmit}>
        <button
          type="submit"
          disabled={controlsDisabled}
          aria-describedby={statusId}
          className="rounded-lg bg-slate-950 px-3 py-2 text-sm font-bold text-white disabled:cursor-not-allowed disabled:bg-slate-300 disabled:text-slate-600"
        >
          Release campaign to production
        </button>
        <p id={statusId} role="status" className="text-sm text-slate-700">
          {visibleState.message}
        </p>
      </form>
    </section>
  );
}
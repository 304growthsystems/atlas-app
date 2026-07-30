"use client";

import { useId, useRef, useState } from "react";
import { useRouter } from "next/navigation";

import {
  releaseCurrentArtworkVersionForPrint,
  type ArtworkPrintReadyReleaseActionResult,
} from "@/app/actions";

export type ArtworkPrintReadyLifecycle =
  | "idle"
  | "submitting"
  | "failed"
  | "terminal";

export interface ArtworkPrintReadyFormProps {
  placementId: string;
  expectedVersionId: string;
  canReleaseForPrint: boolean;
  currentVersionLabel?: string;
}

type PrintReadyState = {
  lifecycle: ArtworkPrintReadyLifecycle;
  message: string;
};

type PrintReadyOperationLock = { current: boolean };
type ReleaseFunction = typeof releaseCurrentArtworkVersionForPrint;

const GENERIC_PRINT_READY_FAILURE =
  "The artwork could not be released as print ready.";
const successResultKeys = [
  "artworkStatus",
  "message",
  "ok",
  "refreshRecommended",
  "replayed",
] as const;
const failureResultKeys = [
  "message",
  "ok",
  "refreshRecommended",
] as const;

export type ArtworkPrintReadyOperationResult =
  | { started: false }
  | {
      started: true;
      result: ArtworkPrintReadyReleaseActionResult;
      terminal: boolean;
      refresh: boolean;
    };

function genericRetryableFailure(): ArtworkPrintReadyReleaseActionResult {
  return {
    ok: false,
    message: GENERIC_PRINT_READY_FAILURE,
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
    sortedOwnKeys.some((key, index) => key !== sortedExpectedKeys[index])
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

export function validateArtworkPrintReadyReleaseResult(
  value: unknown,
): ArtworkPrintReadyReleaseActionResult {
  if (!value || typeof value !== "object") return genericRetryableFailure();

  if (hasExactOwnDataProperties(value, successResultKeys) && value.ok === true) {
    if (
      isSafeMessage(value.message)
      && value.artworkStatus === "print_ready"
      && typeof value.replayed === "boolean"
      && value.refreshRecommended === true
    ) {
      return value as ArtworkPrintReadyReleaseActionResult;
    }

    return genericRetryableFailure();
  }

  if (
    hasExactOwnDataProperties(value, failureResultKeys)
    && value.ok === false
    && isSafeMessage(value.message)
    && typeof value.refreshRecommended === "boolean"
  ) {
    return {
      ok: false,
      message: value.message,
      refreshRecommended: value.refreshRecommended,
    };
  }

  return genericRetryableFailure();
}

export async function performArtworkPrintReadyReleaseOperation({
  placementId,
  expectedVersionId,
  lock,
  release,
  refresh,
  onStart,
  onResult,
}: {
  placementId: string;
  expectedVersionId: string;
  lock: PrintReadyOperationLock;
  release: ReleaseFunction;
  refresh: () => void;
  onStart?: () => void;
  onResult?: (result: ArtworkPrintReadyReleaseActionResult) => void;
}): Promise<ArtworkPrintReadyOperationResult> {
  if (lock.current) return { started: false };
  lock.current = true;
  let terminal = false;
  let shouldRefresh = false;
  onStart?.();

  try {
    const rawResult = await release({
      placementId,
      expectedVersionId,
    });
    const result = validateArtworkPrintReadyReleaseResult(rawResult);
    terminal = result.ok || result.refreshRecommended;
    shouldRefresh = result.refreshRecommended;
    onResult?.(result);
    if (shouldRefresh) {
      try {
        refresh();
      } catch {
        // The authoritative terminal result and lock must survive router failures.
      }
    }
    return { started: true, result, terminal, refresh: shouldRefresh };
  } catch {
    const result = genericRetryableFailure();
    onResult?.(result);
    return { started: true, result, terminal: false, refresh: false };
  } finally {
    if (!terminal) lock.current = false;
  }
}

export function ArtworkPrintReadyForm({
  placementId,
  expectedVersionId,
  canReleaseForPrint,
  currentVersionLabel,
}: ArtworkPrintReadyFormProps) {
  const router = useRouter();
  const baseId = useId();
  const operationLock = useRef(false);
  const [state, setState] = useState<PrintReadyState>({
    lifecycle: "idle",
    message: "",
  });

  if (!canReleaseForPrint) return null;

  const headingId = `${baseId}-heading`;
  const helperId = `${baseId}-helper`;
  const statusId = `${baseId}-status`;
  const isPending = state.lifecycle === "submitting";
  const isTerminal = state.lifecycle === "terminal";
  const controlsDisabled = isPending || isTerminal;

  async function submitRelease() {
    await performArtworkPrintReadyReleaseOperation({
      placementId,
      expectedVersionId,
      lock: operationLock,
      release: releaseCurrentArtworkVersionForPrint,
      refresh: () => router.refresh(),
      onStart: () => {
        setState({
          lifecycle: "submitting",
          message: "Releasing current artwork as print ready...",
        });
      },
      onResult: (result) => {
        setState({
          lifecycle: result.ok || result.refreshRecommended ? "terminal" : "failed",
          message: result.message,
        });
      },
    });
  }

  return (
    <section
      role="group"
      aria-labelledby={headingId}
      aria-describedby={helperId}
      className="mt-4 rounded-xl border border-slate-200 bg-white p-4"
    >
      <h4 id={headingId} className="font-bold text-slate-950">
        Release current artwork for printing
      </h4>
      <p id={helperId} className="mt-2 text-sm text-slate-600">
        This marks the exact approved current version as print ready. It does
        not send files to a vendor or create a print order. The release applies
        to the current immutable version.
      </p>
      {currentVersionLabel && (
        <p className="mt-2 text-sm font-semibold text-slate-800">
          {currentVersionLabel}
        </p>
      )}
      <div className="mt-3 flex flex-wrap items-center gap-3">
        <button
          type="button"
          disabled={controlsDisabled}
          aria-describedby={statusId}
          onClick={submitRelease}
          className="rounded-lg bg-slate-950 px-3 py-2 text-sm font-bold text-white disabled:cursor-not-allowed disabled:bg-slate-300 disabled:text-slate-600"
        >
          Mark current version print ready
        </button>
        <p
          id={statusId}
          role="status"
          aria-live="polite"
          className="text-sm font-semibold text-slate-700"
        >
          {state.message}
        </p>
      </div>
    </section>
  );
}
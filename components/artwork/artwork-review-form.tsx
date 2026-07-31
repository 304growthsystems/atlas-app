"use client";

import { useId, useRef, useState } from "react";
import { useRouter } from "next/navigation";

import {
  reviewCurrentArtworkVersion,
  type ArtworkReviewActionResult,
} from "@/app/actions";

export type ArtworkReviewDecision = "request_revision" | "approve";
export type ArtworkReviewLifecycle =
  | "idle"
  | "submitting_revision"
  | "submitting_approval"
  | "failed"
  | "terminal";

export interface ArtworkReviewFormProps {
  placementId: string;
  expectedVersionId: string;
  canRequestRevision: boolean;
  canApprove: boolean;
  currentVersionLabel?: string;
}

type ReviewState = {
  lifecycle: ArtworkReviewLifecycle;
  message: string;
};

type ReviewOperationLock = { current: boolean };
type ReviewFunction = typeof reviewCurrentArtworkVersion;

const MAX_NOTES_CODE_POINTS = 10_000;
const GENERIC_REVIEW_FAILURE = "The artwork review could not be completed.";
const successResultKeys = [
  "artworkStatus",
  "decision",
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

export type ArtworkReviewOperationResult =
  | { started: false }
  | {
      started: true;
      result: ArtworkReviewActionResult;
      terminal: boolean;
      refresh: boolean;
    };

function genericRetryableFailure(): ArtworkReviewActionResult {
  return {
    ok: false,
    message: GENERIC_REVIEW_FAILURE,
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
      && Object.hasOwn(descriptor, "value")
      && descriptor.enumerable
      && typeof descriptor.get === "undefined"
      && typeof descriptor.set === "undefined";
  });
}

export function validateArtworkReviewResult(
  value: unknown,
  decision: ArtworkReviewDecision,
): ArtworkReviewActionResult {
  if (!value || typeof value !== "object") return genericRetryableFailure();

  if (hasExactOwnDataProperties(value, successResultKeys) && value.ok === true) {
    const expectedStatus =
      decision === "request_revision" ? "revision_required" : "approved";

    if (
      isSafeMessage(value.message)
      && value.decision === decision
      && value.artworkStatus === expectedStatus
      && typeof value.replayed === "boolean"
      && value.refreshRecommended === true
    ) {
      return value as ArtworkReviewActionResult;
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

export async function performArtworkReviewOperation({
  placementId,
  expectedVersionId,
  decision,
  notes,
  lock,
  review,
  refresh,
  onStart,
  onResult,
}: {
  placementId: string;
  expectedVersionId: string;
  decision: ArtworkReviewDecision;
  notes: string;
  lock: ReviewOperationLock;
  review: ReviewFunction;
  refresh: () => void;
  onStart?: () => void;
  onResult?: (result: ArtworkReviewActionResult) => void;
}): Promise<ArtworkReviewOperationResult> {
  if (lock.current) return { started: false };
  lock.current = true;
  let terminal = false;
  let shouldRefresh = false;
  onStart?.();

  try {
    const rawResult = await review({
      placementId,
      expectedVersionId,
      decision,
      notes,
    });
    const result = validateArtworkReviewResult(rawResult, decision);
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

export function ArtworkReviewForm({
  placementId,
  expectedVersionId,
  canRequestRevision,
  canApprove,
  currentVersionLabel,
}: ArtworkReviewFormProps) {
  const router = useRouter();
  const baseId = useId();
  const operationLock = useRef(false);
  const [notes, setNotes] = useState("");
  const [state, setState] = useState<ReviewState>({
    lifecycle: "idle",
    message: "",
  });

  if (!canRequestRevision && !canApprove) return null;

  const headingId = `${baseId}-heading`;
  const notesId = `${baseId}-notes`;
  const helperId = `${baseId}-helper`;
  const countId = `${baseId}-count`;
  const statusId = `${baseId}-status`;
  const notesCodePoints = Array.from(notes).length;
  const notesTooLong = notesCodePoints > MAX_NOTES_CODE_POINTS;
  const isPending =
    state.lifecycle === "submitting_revision"
    || state.lifecycle === "submitting_approval";
  const isTerminal = state.lifecycle === "terminal";
  const controlsDisabled = isPending || isTerminal || notesTooLong;

  async function submitDecision(decision: ArtworkReviewDecision) {
    if (notesTooLong) return;
    await performArtworkReviewOperation({
      placementId,
      expectedVersionId,
      decision,
      notes,
      lock: operationLock,
      review: reviewCurrentArtworkVersion,
      refresh: () => router.refresh(),
      onStart: () => {
        setState({
          lifecycle:
            decision === "request_revision"
              ? "submitting_revision"
              : "submitting_approval",
          message:
            decision === "request_revision"
              ? "Requesting artwork revision..."
              : "Approving current artwork...",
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
      className="mt-4 rounded-xl border border-slate-200 bg-white p-4"
    >
      <h4 id={headingId} className="font-bold text-slate-950">
        Review current artwork
      </h4>
      {currentVersionLabel && (
        <p className="mt-1 text-sm font-semibold text-slate-700">
          {currentVersionLabel}
        </p>
      )}
      <div className="mt-3">
        <label htmlFor={notesId} className="text-sm font-bold text-slate-800">
          Review notes
        </label>
        <p id={helperId} className="mt-1 text-sm text-slate-600">
          Revision requests require an explanation. Approval notes are optional.
          The server applies a separate 2,000-character limit after normalization.
        </p>
        <textarea
          id={notesId}
          aria-describedby={`${helperId} ${countId}`}
          value={notes}
          disabled={isPending || isTerminal}
          onChange={(event) => setNotes(event.target.value)}
          rows={4}
          className="mt-2 w-full rounded-lg border border-slate-300 px-3 py-2 text-sm text-slate-950 shadow-sm disabled:cursor-not-allowed disabled:bg-slate-100 disabled:text-slate-600"
        />
        <p
          id={countId}
          className={
            notesTooLong
              ? "mt-1 text-sm font-semibold text-red-700"
              : "mt-1 text-sm text-slate-500"
          }
        >
          {notesCodePoints} out of 10,000 characters
        </p>
      </div>
      <div className="mt-3 flex flex-wrap gap-2">
        {canRequestRevision && (
          <button
            type="button"
            disabled={controlsDisabled}
            onClick={() => void submitDecision("request_revision")}
            className="rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm font-bold text-slate-800 disabled:cursor-not-allowed disabled:opacity-60"
          >
            Request revision
          </button>
        )}
        {canApprove && (
          <button
            type="button"
            disabled={controlsDisabled}
            onClick={() => void submitDecision("approve")}
            className="rounded-lg bg-slate-950 px-3 py-2 text-sm font-bold text-white disabled:cursor-not-allowed disabled:opacity-60"
          >
            Approve current version
          </button>
        )}
      </div>
      <p
        id={statusId}
        role="status"
        aria-live="polite"
        className="mt-2 min-h-5 text-sm font-semibold text-slate-700"
      >
        {state.message}
      </p>
    </section>
  );
}

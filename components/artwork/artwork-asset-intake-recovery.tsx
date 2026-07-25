"use client";

import { useId, useRef, useState } from "react";
import { useRouter } from "next/navigation";

import {
  abandonArtworkAssetUpload,
  finalizeArtworkAssetUpload,
  type ArtworkAssetIntakeActionResult,
} from "@/app/actions";
import type { ArtworkReservationPresentationState } from "@/lib/view-models/artwork-intake-recovery";

type RecoveryAction = "retry" | "abandon";
type OperationLock = { current: boolean };

export interface ArtworkAssetIntakeRecoveryProps {
  intakeId: string;
  originalFilename: string;
  assetRoleLabel: string;
  expectedMimeType: string;
  expectedByteSizeLabel: string;
  createdAtLabel: string;
  expiresAtLabel: string;
  reservationState: ArtworkReservationPresentationState;
  canRetryFinalize: boolean;
  canAbandon: boolean;
}

interface RecoveryDependencies {
  finalize: (input: {
    intakeId: string;
  }) => Promise<ArtworkAssetIntakeActionResult>;
  abandon: (input: {
    intakeId: string;
  }) => Promise<ArtworkAssetIntakeActionResult>;
  refresh: () => void;
}

export type ArtworkIntakeRecoveryOperationResult =
  | { started: false }
  | {
      started: true;
      action: RecoveryAction;
      message: string;
      isError: boolean;
    };

const RETRY_INTERRUPTED_MESSAGE =
  "Verification was interrupted. Retry verification.";
const ABANDON_INTERRUPTED_MESSAGE =
  "The upload reservation could not be released.";

export async function performArtworkIntakeRecoveryOperation({
  action,
  intakeId,
  lock,
  dependencies,
  onStart,
}: {
  action: RecoveryAction;
  intakeId: string;
  lock: OperationLock;
  dependencies: RecoveryDependencies;
  onStart?: () => void;
}): Promise<ArtworkIntakeRecoveryOperationResult> {
  if (lock.current) return { started: false };
  lock.current = true;
  onStart?.();

  try {
    let result: ArtworkAssetIntakeActionResult;
    try {
      result = action === "retry"
        ? await dependencies.finalize({ intakeId })
        : await dependencies.abandon({ intakeId });
    } catch {
      return {
        started: true,
        action,
        message:
          action === "retry"
            ? RETRY_INTERRUPTED_MESSAGE
            : ABANDON_INTERRUPTED_MESSAGE,
        isError: true,
      };
    }

    if (result.success) {
      try {
        dependencies.refresh();
      } catch {
        // Refresh is presentation-only. The operation lock must still recover.
      }
      return {
        started: true,
        action,
        message: result.message,
        isError: false,
      };
    }

    if (action === "retry" && !result.retryable) {
      try {
        dependencies.refresh();
      } catch {
        // The safe action result remains usable even if refresh is interrupted.
      }
    }

    return {
      started: true,
      action,
      message: result.message,
      isError: true,
    };
  } finally {
    lock.current = false;
  }
}

export function ArtworkAssetIntakeRecovery({
  intakeId,
  originalFilename,
  assetRoleLabel,
  expectedMimeType,
  expectedByteSizeLabel,
  createdAtLabel,
  expiresAtLabel,
  reservationState,
  canRetryFinalize,
  canAbandon,
}: ArtworkAssetIntakeRecoveryProps) {
  const router = useRouter();
  const presentationId = useId();
  const headingId = `${presentationId}-heading`;
  const stateId = `${presentationId}-state`;
  const resultId = `${presentationId}-result`;
  const operationLock = useRef(false);
  const [operation, setOperation] = useState<RecoveryAction | null>(null);
  const [message, setMessage] = useState<string | null>(null);
  const [isError, setIsError] = useState(false);

  const statePresentation = reservationStatePresentation(
    reservationState,
    canRetryFinalize,
    canAbandon,
  );
  const isPending = operation !== null;

  async function run(action: RecoveryAction) {
    const result = await performArtworkIntakeRecoveryOperation({
      action,
      intakeId,
      lock: operationLock,
      dependencies: {
        finalize: finalizeArtworkAssetUpload,
        abandon: abandonArtworkAssetUpload,
        refresh: () => router.refresh(),
      },
      onStart: () => {
        setOperation(action);
        setMessage(null);
        setIsError(false);
      },
    });

    if (!result.started) return;
    setMessage(result.message);
    setIsError(result.isError);
    setOperation(null);
  }

  const liveMessage =
    operation
      ? artworkIntakeRecoveryPendingMessage(operation)
      : message;

  return (
    <article
      aria-labelledby={headingId}
      className="rounded-lg border border-slate-200 bg-white p-3"
    >
      <h5 id={headingId} className="font-bold text-slate-950">
        {originalFilename}
      </h5>
      <dl className="mt-2 grid gap-2 text-sm sm:grid-cols-2">
        <RecoveryDetail label="Asset role" value={assetRoleLabel} />
        <RecoveryDetail label="Expected type" value={expectedMimeType} />
        <RecoveryDetail label="Expected size" value={expectedByteSizeLabel} />
        <RecoveryDetail label="Created" value={createdAtLabel} />
        <RecoveryDetail label="Expires" value={expiresAtLabel} />
      </dl>
      <p id={stateId} className="mt-3 text-sm font-semibold text-slate-800">
        {statePresentation.status}
      </p>
      {statePresentation.instruction && (
        <p className="mt-1 text-sm text-slate-600">
          {statePresentation.instruction}
        </p>
      )}
      <div
        id={resultId}
        role={isError ? "alert" : "status"}
        aria-live="polite"
        className="mt-2 min-h-6 text-sm text-slate-700"
      >
        {liveMessage}
      </div>
      <div className="mt-2 flex flex-wrap gap-2">
        {canRetryFinalize
          && reservationState === "active_object_present" && (
          <button
            type="button"
            onClick={() => run("retry")}
            disabled={isPending}
            aria-describedby={`${stateId} ${resultId}`}
            className="rounded-lg bg-red-700 px-3 py-2 text-sm font-bold text-white disabled:opacity-60"
          >
            Retry verification for {originalFilename}
          </button>
        )}
        {canAbandon && (
          <button
            type="button"
            onClick={() => run("abandon")}
            disabled={isPending}
            aria-describedby={`${stateId} ${resultId}`}
            className="rounded-lg border border-slate-400 bg-white px-3 py-2 text-sm font-bold text-slate-800 disabled:opacity-60"
          >
            Abandon reservation for {originalFilename}
          </button>
        )}
      </div>
    </article>
  );
}

export function artworkIntakeRecoveryPendingMessage(
  action: RecoveryAction,
): string {
  return action === "retry"
    ? "Verifying uploaded asset..."
    : "Abandoning reservation...";
}

function reservationStatePresentation(
  state: ArtworkReservationPresentationState,
  canRetryFinalize: boolean,
  canAbandon: boolean,
): { status: string; instruction: string | null } {
  if (state === "active_object_present") {
    if (!canRetryFinalize && canAbandon) {
      return {
        status:
          "You can no longer verify this upload, but you may abandon the reservation.",
        instruction: null,
      };
    }
    return {
      status: "Upload found — verification required",
      instruction: null,
    };
  }
  if (state === "active_object_missing") {
    return {
      status: "Upload was not completed",
      instruction: "Abandon this reservation, then start a new upload.",
    };
  }
  return {
    status: "Reservation expired",
    instruction: "Abandon this reservation before starting a new upload.",
  };
}

function RecoveryDetail({ label, value }: { label: string; value: string }) {
  return (
    <div>
      <dt className="text-xs text-slate-500">{label}</dt>
      <dd className="font-semibold text-slate-800">{value}</dd>
    </div>
  );
}

"use client";

import { useId, useRef, useState, type FormEvent } from "react";
import { useRouter } from "next/navigation";

import {
  consumeArtworkAssetIntakesIntoVersion,
  type ArtworkIntakeConsumptionActionResult,
  type ArtworkIntakeConsumptionInput,
} from "@/app/actions";
import { artworkSubmissionSources } from "@/lib/domain/artwork";

const MAX_SELECTED_INTAKES = 50;
const MAX_NOTES_LENGTH = 2000;

const submissionSourceLabels: Record<
  (typeof artworkSubmissionSources)[number],
  string
> = {
  staff_entered: "Staff entered",
  advertiser_supplied: "Advertiser supplied",
  designer_created: "Designer created",
};

export type ArtworkIntakeConsumptionLifecycle =
  | "idle"
  | "submitting"
  | "complete"
  | "failed";

export interface ArtworkIntakeConsumptionRecord {
  intakeId: string;
  originalFilename: string;
  assetRoleLabel: string;
  mimeType: string;
  byteSizeLabel: string;
  uploadedAtLabel: string;
}

export interface ArtworkIntakeConsumptionFormProps {
  placementId: string;
  campaignName: string;
  advertiserName: string;
  currentArtworkStatus: "requested" | "revision_required";
  requiredAssetCount: number;
  uploadedIntakes: ArtworkIntakeConsumptionRecord[];
}

type ConsumptionOperationLock = { current: boolean };
type ConsumeFunction = (
  input: ArtworkIntakeConsumptionInput,
) => Promise<ArtworkIntakeConsumptionActionResult>;

export type ArtworkIntakeConsumptionOperationResult =
  | { started: false }
  | {
      started: true;
      lifecycle: "complete" | "failed";
      result: ArtworkIntakeConsumptionActionResult;
    };

function clientFailure(
  fieldErrors: Record<string, string[]>,
): ArtworkIntakeConsumptionActionResult {
  return {
    ok: false,
    message: "Review the artwork version details.",
    fieldErrors,
    refreshRecommended: false,
  };
}

export function validateArtworkIntakeConsumption(
  input: ArtworkIntakeConsumptionInput,
  requiredAssetCount: number,
): ArtworkIntakeConsumptionActionResult | null {
  const fieldErrors: Record<string, string[]> = {};

  if (input.intakeIds.length < requiredAssetCount) {
    fieldErrors.intakeIds = [
      `Select at least ${requiredAssetCount} uploaded ${
        requiredAssetCount === 1 ? "asset" : "assets"
      }.`,
    ];
  } else if (input.intakeIds.length > MAX_SELECTED_INTAKES) {
    fieldErrors.intakeIds = [
      "Select no more than 50 uploaded assets.",
    ];
  }

  if (
    !(artworkSubmissionSources as readonly string[])
      .includes(input.submissionSource)
  ) {
    fieldErrors.submissionSource = ["Select a submission source."];
  }

  if (
    typeof input.notes === "string"
    && input.notes.length > MAX_NOTES_LENGTH
  ) {
    fieldErrors.notes = ["Notes must be 2000 characters or fewer."];
  }

  return Object.keys(fieldErrors).length ? clientFailure(fieldErrors) : null;
}

export function orderedSelectedArtworkIntakeIds(
  uploadedIntakes: ArtworkIntakeConsumptionRecord[],
  selectedIntakeIds: readonly string[],
): string[] {
  const selected = new Set(selectedIntakeIds);
  return uploadedIntakes
    .filter((intake) => selected.has(intake.intakeId))
    .map((intake) => intake.intakeId);
}

export function toggleArtworkIntakeSelection(
  selectedIntakeIds: readonly string[],
  intakeId: string,
  checked: boolean,
): string[] {
  if (!checked) {
    return selectedIntakeIds.filter((selected) => selected !== intakeId);
  }
  if (
    selectedIntakeIds.includes(intakeId)
    || selectedIntakeIds.length >= MAX_SELECTED_INTAKES
  ) {
    return [...selectedIntakeIds];
  }
  return [...selectedIntakeIds, intakeId];
}

export async function performArtworkIntakeConsumptionOperation({
  input,
  requiredAssetCount,
  lock,
  consume,
  refresh,
  onStart,
  onResult,
}: {
  input: ArtworkIntakeConsumptionInput;
  requiredAssetCount: number;
  lock: ConsumptionOperationLock;
  consume: ConsumeFunction;
  refresh: () => void;
  onStart?: () => void;
  onResult?: (
    result: ArtworkIntakeConsumptionActionResult,
    lifecycle: "complete" | "failed",
  ) => void;
}): Promise<ArtworkIntakeConsumptionOperationResult> {
  if (lock.current) return { started: false };
  lock.current = true;
  let terminallyLocked = false;
  onStart?.();

  try {
    const validationFailure = validateArtworkIntakeConsumption(
      input,
      requiredAssetCount,
    );
    const result = validationFailure ?? await consume(input);
    const lifecycle = result.ok ? "complete" : "failed";
    terminallyLocked = result.ok || result.refreshRecommended;

    onResult?.(result, lifecycle);
    if (terminallyLocked) refresh();

    return { started: true, lifecycle, result };
  } catch {
    const result = clientFailure({});
    result.message = "The artwork version could not be recorded.";
    onResult?.(result, "failed");
    return { started: true, lifecycle: "failed", result };
  } finally {
    if (!terminallyLocked) lock.current = false;
  }
}

export function ArtworkIntakeConsumptionForm({
  placementId,
  campaignName,
  advertiserName,
  currentArtworkStatus,
  requiredAssetCount,
  uploadedIntakes,
}: ArtworkIntakeConsumptionFormProps) {
  const router = useRouter();
  const baseId = useId();
  const operationLock = useRef(false);
  const [selectedIntakeIds, setSelectedIntakeIds] = useState<string[]>([]);
  const [submissionSource, setSubmissionSource] = useState("");
  const [notes, setNotes] = useState("");
  const [lifecycle, setLifecycle] =
    useState<ArtworkIntakeConsumptionLifecycle>("idle");
  const [result, setResult] =
    useState<ArtworkIntakeConsumptionActionResult | null>(null);

  const isRevision = currentArtworkStatus === "revision_required";
  const isPending = lifecycle === "submitting";
  const isTerminallyLocked =
    lifecycle === "complete"
    || (
      lifecycle === "failed"
      && result !== null
      && !result.ok
      && result.refreshRecommended
    );
  const controlsDisabled = isPending || isTerminallyLocked;
  const selectionLimitReached =
    selectedIntakeIds.length >= MAX_SELECTED_INTAKES;
  const fieldErrors = result && !result.ok ? result.fieldErrors ?? {} : {};
  const selectionHelpId = `${baseId}-selection-help`;
  const selectionErrorId = `${baseId}-selection-error`;
  const sourceId = `${baseId}-source`;
  const sourceErrorId = `${baseId}-source-error`;
  const notesId = `${baseId}-notes`;
  const notesHelpId = `${baseId}-notes-help`;
  const notesErrorId = `${baseId}-notes-error`;
  const resultId = `${baseId}-result`;
  const headingId = `${baseId}-heading`;
  const formTitle = isRevision
    ? `Submit revised artwork version for ${campaignName}`
    : `Record received artwork version for ${campaignName}`;

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const orderedIntakeIds = orderedSelectedArtworkIntakeIds(
      uploadedIntakes,
      selectedIntakeIds,
    );

    await performArtworkIntakeConsumptionOperation({
      input: {
        placementId,
        intakeIds: orderedIntakeIds,
        submissionSource,
        notes,
      },
      requiredAssetCount,
      lock: operationLock,
      consume: consumeArtworkAssetIntakesIntoVersion,
      refresh: () => router.refresh(),
      onStart: () => {
        setLifecycle("submitting");
        setResult(null);
      },
      onResult: (nextResult, nextLifecycle) => {
        setResult(nextResult);
        setLifecycle(nextLifecycle);
      },
    });
  }

  return (
    <form
      aria-labelledby={headingId}
      className="mt-4 rounded-xl border border-red-200 bg-red-50/40 p-4"
      noValidate
      onSubmit={submit}
    >
      <div>
        <h4 id={headingId} className="font-bold text-slate-950">
          {formTitle}
        </h4>
        <p className="mt-1 text-sm text-slate-600">
          {advertiserName} · Current artwork status:{" "}
          {isRevision ? "Revision required" : "Requested"}
        </p>
      </div>

      <fieldset
        className="mt-4"
        disabled={controlsDisabled}
        aria-describedby={[
          selectionHelpId,
          fieldErrors.intakeIds?.length ? selectionErrorId : null,
        ].filter(Boolean).join(" ")}
      >
        <legend className="text-sm font-bold text-slate-900">
          Uploaded assets to include
        </legend>
        <p id={selectionHelpId} className="mt-1 text-sm text-slate-600">
          Select at least {requiredAssetCount} uploaded{" "}
          {requiredAssetCount === 1 ? "asset" : "assets"}.{" "}
          {selectedIntakeIds.length} selected.
          {selectionLimitReached
            ? " Maximum 50 uploaded assets can be selected."
            : ""}
        </p>
        {fieldErrors.intakeIds?.length ? (
          <p
            id={selectionErrorId}
            className="mt-1 text-sm font-semibold text-red-800"
          >
            {fieldErrors.intakeIds.join(" ")}
          </p>
        ) : null}
        <div className="mt-3 grid gap-2">
          {uploadedIntakes.map((intake, index) => {
            const checkboxId = `${baseId}-asset-${index}`;
            const checked = selectedIntakeIds.includes(intake.intakeId);
            const checkboxLabel = [
              intake.originalFilename,
              intake.assetRoleLabel,
              intake.mimeType,
              intake.byteSizeLabel,
              `Uploaded ${intake.uploadedAtLabel}`,
            ].join(", ");

            return (
              <label
                key={intake.intakeId}
                htmlFor={checkboxId}
                className="flex cursor-pointer gap-3 rounded-lg border border-slate-200 bg-white p-3"
              >
                <input
                  id={checkboxId}
                  type="checkbox"
                  checked={checked}
                  aria-label={checkboxLabel}
                  disabled={
                    controlsDisabled || (selectionLimitReached && !checked)
                  }
                  aria-describedby={[
                    selectionHelpId,
                    fieldErrors.intakeIds?.length
                      ? selectionErrorId
                      : null,
                  ].filter(Boolean).join(" ")}
                  onChange={(event) => {
                    const nextChecked = event.currentTarget.checked;
                    setSelectedIntakeIds((current) =>
                      toggleArtworkIntakeSelection(
                        current,
                        intake.intakeId,
                        nextChecked,
                      ),
                    );
                    if (fieldErrors.intakeIds?.length) setResult(null);
                  }}
                  className="mt-1 size-4"
                />
                <span className="min-w-0">
                  <span className="block font-bold text-slate-950">
                    {intake.originalFilename}
                  </span>
                  <span className="mt-1 block text-sm text-slate-600">
                    {intake.assetRoleLabel} · {intake.mimeType} ·{" "}
                    {intake.byteSizeLabel}
                  </span>
                  <span className="mt-1 block text-sm text-slate-600">
                    Uploaded {intake.uploadedAtLabel}
                  </span>
                </span>
              </label>
            );
          })}
        </div>
      </fieldset>

      <div className="mt-4 grid gap-4 md:grid-cols-2">
        <div>
          <label
            htmlFor={sourceId}
            className="text-sm font-bold text-slate-900"
          >
            Submission source
          </label>
          <select
            id={sourceId}
            value={submissionSource}
            disabled={controlsDisabled}
            aria-invalid={Boolean(fieldErrors.submissionSource?.length)}
            aria-describedby={
              fieldErrors.submissionSource?.length
                ? sourceErrorId
                : undefined
            }
            onChange={(event) => {
              setSubmissionSource(event.currentTarget.value);
              if (fieldErrors.submissionSource?.length) setResult(null);
            }}
            className="mt-1 w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm"
          >
            <option value="">Select a submission source</option>
            {artworkSubmissionSources.map((source) => (
              <option key={source} value={source}>
                {submissionSourceLabels[source]}
              </option>
            ))}
          </select>
          {fieldErrors.submissionSource?.length ? (
            <p
              id={sourceErrorId}
              className="mt-1 text-sm font-semibold text-red-800"
            >
              {fieldErrors.submissionSource.join(" ")}
            </p>
          ) : null}
        </div>

        <div>
          <label
            htmlFor={notesId}
            className="text-sm font-bold text-slate-900"
          >
            Notes (optional)
          </label>
          <textarea
            id={notesId}
            value={notes}
            maxLength={MAX_NOTES_LENGTH}
            disabled={controlsDisabled}
            aria-invalid={Boolean(fieldErrors.notes?.length)}
            aria-describedby={[
              notesHelpId,
              fieldErrors.notes?.length ? notesErrorId : null,
            ].filter(Boolean).join(" ")}
            onChange={(event) => {
              setNotes(event.currentTarget.value);
              if (fieldErrors.notes?.length) setResult(null);
            }}
            rows={4}
            className="mt-1 w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm"
          />
          <p id={notesHelpId} className="mt-1 text-xs text-slate-500">
            Up to 2000 characters. Blank notes are stored as no notes.
          </p>
          {fieldErrors.notes?.length ? (
            <p
              id={notesErrorId}
              className="mt-1 text-sm font-semibold text-red-800"
            >
              {fieldErrors.notes.join(" ")}
            </p>
          ) : null}
        </div>
      </div>

      {result && !result.ok && result.formErrors?.length ? (
        <p className="mt-3 text-sm font-semibold text-red-800">
          {result.formErrors.join(" ")}
        </p>
      ) : null}

      <div
        id={resultId}
        role={lifecycle === "failed" ? "alert" : "status"}
        aria-live="polite"
        className="mt-3 min-h-6 text-sm font-semibold text-slate-800"
      >
        {isPending ? "Recording artwork version..." : result?.message}
      </div>

      <button
        type="submit"
        disabled={controlsDisabled}
        aria-describedby={resultId}
        className="mt-3 rounded-lg bg-red-700 px-4 py-2 text-sm font-bold text-white disabled:opacity-60"
      >
        {isRevision
          ? "Submit revised artwork version"
          : "Record received artwork version"}
      </button>
    </form>
  );
}

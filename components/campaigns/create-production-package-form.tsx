"use client";

import { useId, useRef, useState } from "react";
import { useRouter } from "next/navigation";

import {
  createCampaignProductionPackage,
  type CreateCampaignProductionPackageActionResult,
} from "@/app/actions";
import { hasExactOwnDataKeys, isCanonicalUuid } from "@/lib/validation";

export interface CreateProductionPackageFormProps {
  campaignId: string;
  canCreate: boolean;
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

type FormValues = {
  finishedWidth: string;
  finishedHeight: string;
  dimensionUnit: "in" | "mm";
  bleed: string;
  safeMargin: string;
  printedSides: string;
  colorMode: string;
  minimumResolutionDpi: string;
  stockSubstrate: string;
  finishCoating: string;
  outputProfile: string;
  preferredPrintMethod: string;
  proofType: string;
  quantityTolerancePercent: string;
  productionNotes: string;
};

const INVALID_CAMPAIGN_ID_MESSAGE =
  "This campaign reference is invalid. Refresh the page and try again.";
const MALFORMED_RESULT_MESSAGE = "Production package could not be created safely.";
const INVALID_INPUT_MESSAGE = "Review the production package details.";

const successKeys = ["message", "ok", "refreshRecommended", "replayed"] as const;
const failureKeys = ["message", "ok", "refreshRecommended"] as const;

function genericFailure(
  message = MALFORMED_RESULT_MESSAGE,
): CreateCampaignProductionPackageActionResult {
  return {
    ok: false,
    message,
    refreshRecommended: false,
  };
}

function isSafeMessage(value: unknown): value is string {
  return typeof value === "string" && value.trim().length > 0;
}

export function validateCreateCampaignProductionPackageActionResult(
  value: unknown,
): CreateCampaignProductionPackageActionResult {
  if (
    hasExactOwnDataKeys(value, successKeys)
    && value.ok === true
    && isSafeMessage(value.message)
    && typeof value.replayed === "boolean"
    && value.refreshRecommended === true
  ) {
    return value as CreateCampaignProductionPackageActionResult;
  }

  if (
    hasExactOwnDataKeys(value, failureKeys)
    && value.ok === false
    && isSafeMessage(value.message)
    && value.refreshRecommended === false
  ) {
    return value as CreateCampaignProductionPackageActionResult;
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

function canonicalDecimalText(value: string): string | null {
  const trimmed = value.trim();
  if (!/^(0|[1-9][0-9]*)(\.[0-9]+)?$/u.test(trimmed)) {
    return null;
  }
  return trimmed;
}

function canonicalIntegerText(value: string): number | null {
  const trimmed = value.trim();
  if (!/^(0|[1-9][0-9]*)$/u.test(trimmed)) {
    return null;
  }
  const parsed = Number(trimmed);
  if (!Number.isSafeInteger(parsed) || parsed <= 0) {
    return null;
  }
  return parsed;
}

function requiredText(value: string): string | null {
  const trimmed = value.trim();
  return trimmed.length > 0 ? trimmed : null;
}

function nullableText(value: string): string | null {
  const trimmed = value.trim();
  return trimmed.length === 0 ? null : trimmed;
}

function validateSubmissionValues(values: FormValues): {
  specifications: {
    finishedWidth: string;
    finishedHeight: string;
    dimensionUnit: "in" | "mm";
    bleed: string;
    safeMargin: string;
    printedSides: number;
    colorMode: string;
    minimumResolutionDpi: number;
    stockSubstrate: string;
    finishCoating: string;
    outputProfile: string | null;
    preferredPrintMethod: string | null;
    proofType: string | null;
    quantityTolerancePercent: string | null;
    productionNotes: string | null;
  };
} | null {
  const finishedWidth = canonicalDecimalText(values.finishedWidth);
  const finishedHeight = canonicalDecimalText(values.finishedHeight);
  const bleed = canonicalDecimalText(values.bleed);
  const safeMargin = canonicalDecimalText(values.safeMargin);
  const printedSides = canonicalIntegerText(values.printedSides);
  const minimumResolutionDpi = canonicalIntegerText(values.minimumResolutionDpi);
  const colorMode = requiredText(values.colorMode);
  const stockSubstrate = requiredText(values.stockSubstrate);
  const finishCoating = requiredText(values.finishCoating);
  const quantityTolerancePercent = values.quantityTolerancePercent.trim().length > 0
    ? canonicalDecimalText(values.quantityTolerancePercent)
    : null;

  if (
    !finishedWidth
    || !finishedHeight
    || !bleed
    || !safeMargin
    || printedSides === null
    || minimumResolutionDpi === null
    || !colorMode
    || !stockSubstrate
    || !finishCoating
    || (values.quantityTolerancePercent.trim().length > 0 && quantityTolerancePercent === null)
  ) {
    return null;
  }

  return {
    specifications: {
      finishedWidth,
      finishedHeight,
      dimensionUnit: values.dimensionUnit,
      bleed,
      safeMargin,
      printedSides,
      colorMode,
      minimumResolutionDpi,
      stockSubstrate,
      finishCoating,
      outputProfile: nullableText(values.outputProfile),
      preferredPrintMethod: nullableText(values.preferredPrintMethod),
      proofType: nullableText(values.proofType),
      quantityTolerancePercent,
      productionNotes: nullableText(values.productionNotes),
    },
  };
}

export function CreateProductionPackageForm({
  campaignId,
  canCreate,
}: CreateProductionPackageFormProps) {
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
  const [values, setValues] = useState<FormValues>({
    finishedWidth: "",
    finishedHeight: "",
    dimensionUnit: "in",
    bleed: "",
    safeMargin: "",
    printedSides: "",
    colorMode: "",
    minimumResolutionDpi: "",
    stockSubstrate: "",
    finishCoating: "",
    outputProfile: "",
    preferredPrintMethod: "",
    proofType: "",
    quantityTolerancePercent: "",
    productionNotes: "",
  });

  const visibleState = state.campaignId === campaignId
    ? state
    : { campaignId, lifecycle: "idle", message: "" as const };

  const controlsDisabled =
    !canCreate
    || visibleState.lifecycle === "submitting"
    || visibleState.lifecycle === "terminal";

  async function handleSubmit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();

    if (attemptRef.current?.canonicalPayloadFingerprint !== campaignId) {
      submissionLock.current = false;
      terminalLock.current = false;
      attemptRef.current = null;
    }

    if (submissionLock.current || terminalLock.current || !canCreate) {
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

    const validated = validateSubmissionValues(values);
    if (!validated) {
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
      message: "Creating production package...",
    });

    let terminal = false;

    try {
      const rawResult = await createCampaignProductionPackage({
        campaignId,
        operationId: attempt.operationId,
        specifications: validated.specifications,
      });
      const result = validateCreateCampaignProductionPackageActionResult(rawResult);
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
        Create production package
      </h3>
      <p className="mt-2 text-sm text-slate-600">
        Enter printer-facing specifications to generate the immutable production
        package for this campaign.
      </p>
      <form className="mt-4 grid gap-4" onSubmit={handleSubmit}>
        <div className="grid gap-3 sm:grid-cols-2">
          <label className="grid gap-1 text-sm text-slate-800">
            <span className="font-semibold">Finished width</span>
            <span className="text-xs text-slate-500">Final trimmed width of the printed piece.</span>
            <input
              value={values.finishedWidth}
              onChange={(event) => {
                setValues((current) => ({
                  ...current,
                  finishedWidth: event.target.value,
                }));
              }}
              disabled={controlsDisabled}
              className="rounded-lg border border-slate-300 px-3 py-2"
              name="finishedWidth"
              inputMode="decimal"
              autoComplete="off"
              required
            />
          </label>
          <label className="grid gap-1 text-sm text-slate-800">
            <span className="font-semibold">Finished height</span>
            <span className="text-xs text-slate-500">Final trimmed height of the printed piece.</span>
            <input
              value={values.finishedHeight}
              onChange={(event) => {
                setValues((current) => ({
                  ...current,
                  finishedHeight: event.target.value,
                }));
              }}
              disabled={controlsDisabled}
              className="rounded-lg border border-slate-300 px-3 py-2"
              name="finishedHeight"
              inputMode="decimal"
              autoComplete="off"
              required
            />
          </label>
          <label className="grid gap-1 text-sm text-slate-800">
            <span className="font-semibold">Unit</span>
            <select
              value={values.dimensionUnit}
              onChange={(event) => {
                setValues((current) => ({
                  ...current,
                  dimensionUnit: event.target.value as "in" | "mm",
                }));
              }}
              disabled={controlsDisabled}
              className="rounded-lg border border-slate-300 px-3 py-2"
              name="dimensionUnit"
            >
              <option value="in">Inches</option>
              <option value="mm">Millimeters</option>
            </select>
          </label>
          <label className="grid gap-1 text-sm text-slate-800">
            <span className="font-semibold">Bleed</span>
            <input
              value={values.bleed}
              onChange={(event) => {
                setValues((current) => ({
                  ...current,
                  bleed: event.target.value,
                }));
              }}
              disabled={controlsDisabled}
              className="rounded-lg border border-slate-300 px-3 py-2"
              name="bleed"
              inputMode="decimal"
              autoComplete="off"
              required
            />
          </label>
          <label className="grid gap-1 text-sm text-slate-800">
            <span className="font-semibold">Safe margin</span>
            <input
              value={values.safeMargin}
              onChange={(event) => {
                setValues((current) => ({
                  ...current,
                  safeMargin: event.target.value,
                }));
              }}
              disabled={controlsDisabled}
              className="rounded-lg border border-slate-300 px-3 py-2"
              name="safeMargin"
              inputMode="decimal"
              autoComplete="off"
              required
            />
          </label>
          <label className="grid gap-1 text-sm text-slate-800">
            <span className="font-semibold">Printed sides</span>
            <input
              value={values.printedSides}
              onChange={(event) => {
                setValues((current) => ({
                  ...current,
                  printedSides: event.target.value,
                }));
              }}
              disabled={controlsDisabled}
              className="rounded-lg border border-slate-300 px-3 py-2"
              name="printedSides"
              inputMode="numeric"
              autoComplete="off"
              required
            />
          </label>
          <label className="grid gap-1 text-sm text-slate-800">
            <span className="font-semibold">Color mode</span>
            <input
              value={values.colorMode}
              onChange={(event) => {
                setValues((current) => ({
                  ...current,
                  colorMode: event.target.value,
                }));
              }}
              disabled={controlsDisabled}
              className="rounded-lg border border-slate-300 px-3 py-2"
              name="colorMode"
              autoComplete="off"
              required
            />
          </label>
          <label className="grid gap-1 text-sm text-slate-800">
            <span className="font-semibold">Minimum resolution DPI</span>
            <input
              value={values.minimumResolutionDpi}
              onChange={(event) => {
                setValues((current) => ({
                  ...current,
                  minimumResolutionDpi: event.target.value,
                }));
              }}
              disabled={controlsDisabled}
              className="rounded-lg border border-slate-300 px-3 py-2"
              name="minimumResolutionDpi"
              inputMode="numeric"
              autoComplete="off"
              required
            />
          </label>
          <label className="grid gap-1 text-sm text-slate-800">
            <span className="font-semibold">Stock/substrate</span>
            <input
              value={values.stockSubstrate}
              onChange={(event) => {
                setValues((current) => ({
                  ...current,
                  stockSubstrate: event.target.value,
                }));
              }}
              disabled={controlsDisabled}
              className="rounded-lg border border-slate-300 px-3 py-2"
              name="stockSubstrate"
              autoComplete="off"
              required
            />
          </label>
          <label className="grid gap-1 text-sm text-slate-800">
            <span className="font-semibold">Finish/coating</span>
            <input
              value={values.finishCoating}
              onChange={(event) => {
                setValues((current) => ({
                  ...current,
                  finishCoating: event.target.value,
                }));
              }}
              disabled={controlsDisabled}
              className="rounded-lg border border-slate-300 px-3 py-2"
              name="finishCoating"
              autoComplete="off"
              required
            />
          </label>
          <label className="grid gap-1 text-sm text-slate-800">
            <span className="font-semibold">Output/ICC profile</span>
            <input
              value={values.outputProfile}
              onChange={(event) => {
                setValues((current) => ({
                  ...current,
                  outputProfile: event.target.value,
                }));
              }}
              disabled={controlsDisabled}
              className="rounded-lg border border-slate-300 px-3 py-2"
              name="outputProfile"
              autoComplete="off"
            />
          </label>
          <label className="grid gap-1 text-sm text-slate-800">
            <span className="font-semibold">Preferred print method</span>
            <input
              value={values.preferredPrintMethod}
              onChange={(event) => {
                setValues((current) => ({
                  ...current,
                  preferredPrintMethod: event.target.value,
                }));
              }}
              disabled={controlsDisabled}
              className="rounded-lg border border-slate-300 px-3 py-2"
              name="preferredPrintMethod"
              autoComplete="off"
            />
          </label>
          <label className="grid gap-1 text-sm text-slate-800">
            <span className="font-semibold">Proof type</span>
            <input
              value={values.proofType}
              onChange={(event) => {
                setValues((current) => ({
                  ...current,
                  proofType: event.target.value,
                }));
              }}
              disabled={controlsDisabled}
              className="rounded-lg border border-slate-300 px-3 py-2"
              name="proofType"
              autoComplete="off"
            />
          </label>
          <label className="grid gap-1 text-sm text-slate-800">
            <span className="font-semibold">Quantity tolerance %</span>
            <input
              value={values.quantityTolerancePercent}
              onChange={(event) => {
                setValues((current) => ({
                  ...current,
                  quantityTolerancePercent: event.target.value,
                }));
              }}
              disabled={controlsDisabled}
              className="rounded-lg border border-slate-300 px-3 py-2"
              name="quantityTolerancePercent"
              inputMode="decimal"
              autoComplete="off"
            />
          </label>
        </div>
        <label className="grid gap-1 text-sm text-slate-800">
          <span className="font-semibold">Printer-facing production notes</span>
          <textarea
            value={values.productionNotes}
            onChange={(event) => {
              setValues((current) => ({
                ...current,
                productionNotes: event.target.value,
              }));
            }}
            disabled={controlsDisabled}
            className="min-h-24 rounded-lg border border-slate-300 px-3 py-2"
            name="productionNotes"
          />
        </label>
        <div className="flex flex-wrap items-center gap-3">
          <button
            type="submit"
            disabled={controlsDisabled}
            className="rounded-lg bg-slate-950 px-3 py-2 text-sm font-bold text-white disabled:cursor-not-allowed disabled:bg-slate-300 disabled:text-slate-600"
          >
            Create production package
          </button>
          <p role="status" className="text-sm text-slate-700">
            {visibleState.message}
          </p>
        </div>
      </form>
    </section>
  );
}

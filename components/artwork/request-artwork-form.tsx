"use client";

import { useActionState, useId } from "react";
import { requestPlacementArtwork } from "@/app/actions";
import type { ActionState } from "@/lib/validation";

type RequestArtworkValues = {
  requirementSummary: string;
  requiredAssetCount: string;
  dueAt: string;
};

type RequestArtworkState = ActionState & { values?: RequestArtworkValues };

export interface RequestArtworkFormProps {
  placementId: string;
  campaignName: string;
  advertiserName: string;
  artworkStatus: string;
  initialValues?: Partial<RequestArtworkValues>;
}

const initialState: RequestArtworkState = {};
type ArtworkRequestAction = (state: ActionState, formData: FormData) => Promise<ActionState>;

export function normalizeArtworkRequestFormData(formData: FormData): { formData: FormData; values: RequestArtworkValues } {
  const values = {
    requirementSummary: String(formData.get("requirementSummary") ?? ""),
    requiredAssetCount: String(formData.get("requiredAssetCount") ?? ""),
    dueAt: String(formData.get("dueAt") ?? ""),
  };
  const normalized = new FormData();

  for (const [key, value] of formData.entries()) normalized.set(key, value);

  const dueAt = values.dueAt.trim();
  normalized.set("dueAt", localDateTimeToIso(dueAt) ?? values.dueAt);

  return { formData: normalized, values };
}

function localDateTimeToIso(value: string): string | null {
  const match = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})$/.exec(value);
  if (!match) return null;

  const [year, month, day, hour, minute] = match.slice(1).map(Number);
  const parsed = new Date(0);
  parsed.setFullYear(year, month - 1, day);
  parsed.setHours(hour, minute, 0, 0);
  if (Number.isNaN(parsed.getTime()) || !hasLocalParts(parsed, year, month, day, hour, minute)) return null;

  for (let deltaMinutes = -1440; deltaMinutes <= 1440; deltaMinutes += 1) {
    if (deltaMinutes === 0) continue;
    const alternate = new Date(parsed.getTime() + deltaMinutes * 60_000);
    if (hasLocalParts(alternate, year, month, day, hour, minute)) return null;
  }

  return parsed.toISOString();
}

function hasLocalParts(date: Date, year: number, month: number, day: number, hour: number, minute: number): boolean {
  return date.getFullYear() === year
    && date.getMonth() === month - 1
    && date.getDate() === day
    && date.getHours() === hour
    && date.getMinutes() === minute;
}

export function createArtworkRequestAction(action: ArtworkRequestAction = requestPlacementArtwork) {
  return async (_previous: RequestArtworkState, submitted: FormData): Promise<RequestArtworkState> => {
    const normalized = normalizeArtworkRequestFormData(submitted);
    const result = await action({}, normalized.formData);
    return result.success ? { success: result.success, message: result.message, errors: result.errors } : { ...result, values: normalized.values };
  };
}

export function RequestArtworkForm({ placementId, campaignName, advertiserName, artworkStatus, initialValues = {} }: RequestArtworkFormProps) {
  const formId = useId();
  const headingId = `${formId}-heading`;
  const summaryHelpId = `${formId}-summary-help`;
  const summaryErrorId = `${formId}-summary-error`;
  const assetCountErrorId = `${formId}-asset-count-error`;
  const dueHelpId = `${formId}-due-help`;
  const dueErrorId = `${formId}-due-error`;
  const [state, action, pending] = useActionState(createArtworkRequestAction(), initialState);
  const values = state.values ?? initialValues;
  const requirementSummaryError = state.errors?.requirementSummary?.[0];
  const requiredAssetCountError = state.errors?.requiredAssetCount?.[0];
  const dueAtError = state.errors?.dueAt?.[0];
  const formError = state.errors?.placementId?.[0] ?? state.message;
  const messageIsSuccess = state.success === true;

  return <form action={action} className="w-full space-y-4 rounded-xl border border-red-200 bg-red-50 p-4" noValidate aria-labelledby={headingId}>
    <input type="hidden" name="placementId" value={placementId} />
    <div>
      <p className="text-xs font-bold uppercase tracking-[0.16em] text-red-700">Request artwork</p>
      <h4 id={headingId} className="mt-1 text-base font-bold text-slate-950">{campaignName}</h4>
      <p className="text-sm text-slate-600">{advertiserName} · Current status: {artworkStatus}</p>
    </div>
    <label className="grid gap-1.5 text-sm font-semibold text-slate-900">
      Requirement summary
      <textarea name="requirementSummary" required maxLength={2000} defaultValue={values.requirementSummary ?? ""} aria-invalid={!!requirementSummaryError} aria-describedby={`${summaryHelpId}${requirementSummaryError ? ` ${summaryErrorId}` : ""}`} className={`min-h-28 rounded-lg border bg-white px-3 py-2.5 font-normal ${requirementSummaryError ? "border-red-600" : "border-slate-300"}`} />
      <span id={summaryHelpId} className="text-xs font-normal text-slate-600">Describe the needed artwork, formats, copy, and placement-specific constraints.</span>
      {requirementSummaryError && <span id={summaryErrorId} className="text-xs font-normal text-red-700">{requirementSummaryError}</span>}
    </label>
    <div className="grid gap-4 sm:grid-cols-2">
      <label className="grid gap-1.5 text-sm font-semibold text-slate-900">
        Required asset count
        <input name="requiredAssetCount" type="number" required min={1} max={50} step={1} defaultValue={values.requiredAssetCount ?? ""} aria-invalid={!!requiredAssetCountError} aria-describedby={requiredAssetCountError ? assetCountErrorId : undefined} className={`rounded-lg border bg-white px-3 py-2.5 font-normal ${requiredAssetCountError ? "border-red-600" : "border-slate-300"}`} />
        {requiredAssetCountError && <span id={assetCountErrorId} className="text-xs font-normal text-red-700">{requiredAssetCountError}</span>}
      </label>
      <label className="grid gap-1.5 text-sm font-semibold text-slate-900">
        Due date and time
        <input name="dueAt" type="datetime-local" required defaultValue={values.dueAt ?? ""} aria-invalid={!!dueAtError} aria-describedby={`${dueHelpId}${dueAtError ? ` ${dueErrorId}` : ""}`} className={`rounded-lg border bg-white px-3 py-2.5 font-normal ${dueAtError ? "border-red-600" : "border-slate-300"}`} />
        <span id={dueHelpId} className="text-xs font-normal text-slate-600">Uses this browser&apos;s current time zone. Choose another time if daylight saving time skips or repeats the selected time.</span>
        {dueAtError && <span id={dueErrorId} className="text-xs font-normal text-red-700">{dueAtError}</span>}
      </label>
    </div>
    {formError && <p role={messageIsSuccess ? "status" : "alert"} aria-live="polite" className={`rounded-lg p-3 text-sm ${messageIsSuccess ? "bg-emerald-50 text-emerald-800" : "bg-white text-red-800"}`}>{formError}</p>}
    <button type="submit" disabled={pending} aria-disabled={pending} className="rounded-lg bg-red-700 px-4 py-2.5 text-sm font-bold text-white disabled:opacity-60">{pending ? "Requesting artwork..." : "Request artwork"}</button>
  </form>;
}

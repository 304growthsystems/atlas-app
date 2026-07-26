"use client";

import {
  useId,
  useRef,
  useState,
  type FormEvent,
} from "react";

import {
  abandonArtworkAssetUpload,
  finalizeArtworkAssetUpload,
  reserveArtworkAssetUpload,
  type ArtworkAssetIntakeActionResult,
  type ArtworkAssetReservationResult,
  type ArtworkAssetUploadReservationInput,
} from "@/app/actions";
import { createClient } from "@/lib/supabase/browser";
import { browserArtworkMimeTypes } from "@/lib/domain/artwork";

const MAX_FILE_SIZE = 104857600;
const FILE_ACCEPT =
  ".png,.jpg,.jpeg,.webp,.pdf,image/png,image/jpeg,image/webp,application/pdf";
const SUPPORTED_MIME_TYPES = new Set<string>(browserArtworkMimeTypes);

export type ArtworkUploadStage =
  | "idle"
  | "reserving"
  | "uploading"
  | "finalizing"
  | "finalize_failed"
  | "complete"
  | "failed";

type UploadFunction = (
  bucket: string,
  objectPath: string,
  file: File,
) => Promise<{ error: unknown | null }>;

interface BrowserStorageClient {
  storage: {
    from: (bucket: string) => {
      upload: (
        objectPath: string,
        file: File,
        options: { contentType: string; upsert: false },
      ) => Promise<{ error: unknown | null }>;
    };
  };
}

export interface ArtworkUploadDependencies {
  reserve: (
    input: ArtworkAssetUploadReservationInput,
  ) => Promise<ArtworkAssetReservationResult>;
  upload: UploadFunction;
  finalize: (
    input: { intakeId: string },
  ) => Promise<ArtworkAssetIntakeActionResult>;
  abandon: (
    input: { intakeId: string },
  ) => Promise<ArtworkAssetIntakeActionResult>;
}

export type ArtworkUploadFlowResult =
  | { stage: "complete"; message: string }
  | { stage: "failed"; message: string }
  | {
      stage: "finalize_failed";
      message: string;
      intakeId: string;
    };

const FINALIZATION_INTERRUPTED_MESSAGE =
  "Verification was interrupted. Retry verification.";

export interface ArtworkAssetUploadFormProps {
  placementId: string;
  campaignName: string;
  advertiserName: string;
  artworkStatus: string;
  requirementSummary?: string;
  requiredAssetCount?: number;
}

function storageErrorMessage(error: unknown): string {
  const candidate =
    typeof error === "object" && error !== null
      ? error as { message?: unknown; status?: unknown; statusCode?: unknown }
      : {};
  const status = String(candidate.statusCode ?? candidate.status ?? "");
  const message = String(candidate.message ?? "").toLowerCase();

  if (status === "401" || status === "403") {
    return "Upload authorization failed.";
  }
  if (status === "409" || message.includes("already exists")) {
    return "The artwork asset already exists.";
  }
  if (
    error instanceof TypeError
    || message.includes("network")
    || message.includes("fetch")
  ) {
    return "A network interruption stopped the upload.";
  }

  return "The artwork asset upload could not be completed.";
}

export function validateArtworkFile(file: File | null): string | null {
  if (!file) return "Select one artwork file.";
  if (file.size === 0) return "The selected file is empty.";
  if (!Number.isSafeInteger(file.size) || file.size < 0) {
    return "The selected file size is invalid.";
  }
  if (file.size > MAX_FILE_SIZE) {
    return "The selected file must be 100 MiB or smaller.";
  }
  if (!SUPPORTED_MIME_TYPES.has(file.type)) {
    return "Select a PNG, JPEG, WebP, or PDF file.";
  }
  return null;
}

export function artworkUploadStageMessage(
  stage: ArtworkUploadStage,
  message: string | null,
): string | null {
  if (stage === "reserving") return "Preparing secure upload...";
  if (stage === "uploading") return "Uploading artwork asset...";
  if (stage === "finalizing") return "Verifying uploaded asset...";
  return message;
}

export async function orchestrateArtworkAssetUpload(
  input: {
    placementId: string;
    assetRole: string;
    file: File;
  },
  dependencies: ArtworkUploadDependencies,
  onStage: (stage: ArtworkUploadStage) => void,
): Promise<ArtworkUploadFlowResult> {
  onStage("reserving");
  let reservation: ArtworkAssetReservationResult;
  try {
    reservation = await dependencies.reserve({
      placementId: input.placementId,
      assetRole: input.assetRole,
      originalFilename: input.file.name,
      expectedMimeType: input.file.type,
      expectedByteSize: input.file.size,
    });
  } catch {
    return {
      stage: "failed",
      message: "The secure upload could not be prepared. Please try again.",
    };
  }

  if (!reservation.success) {
    return {
      stage: "failed",
      message: reservation.message,
    };
  }

  onStage("uploading");
  let uploadResult: { error: unknown | null };
  try {
    uploadResult = await dependencies.upload(
      reservation.bucket,
      reservation.objectPath,
      input.file,
    );
  } catch (error) {
    uploadResult = { error };
  }

  if (uploadResult.error) {
    try {
      await dependencies.abandon({ intakeId: reservation.intakeId });
    } catch {
      // Abandonment is best effort. The user-facing upload error stays safe and
      // does not claim that the reservation was released.
    }
    return {
      stage: "failed",
      message: storageErrorMessage(uploadResult.error),
    };
  }

  onStage("finalizing");
  let finalization: ArtworkAssetIntakeActionResult;
  try {
    finalization = await dependencies.finalize({
      intakeId: reservation.intakeId,
    });
  } catch {
    return {
      stage: "finalize_failed",
      message: FINALIZATION_INTERRUPTED_MESSAGE,
      intakeId: reservation.intakeId,
    };
  }

  if (finalization.success) {
    return {
      stage: "complete",
      message: finalization.message,
    };
  }

  if (finalization.retryable) {
    return {
      stage: "finalize_failed",
      message: finalization.message,
      intakeId: reservation.intakeId,
    };
  }

  if (finalization.mayAbandon) {
    try {
      await dependencies.abandon({ intakeId: reservation.intakeId });
    } catch {
      // Best effort only; never expose or persist the reservation details.
    }
  }

  return {
    stage: "failed",
    message: finalization.message,
  };
}

export async function retryArtworkAssetFinalization(
  intakeId: string,
  dependencies: Pick<ArtworkUploadDependencies, "finalize" | "abandon">,
): Promise<ArtworkUploadFlowResult> {
  let result: ArtworkAssetIntakeActionResult;
  try {
    result = await dependencies.finalize({ intakeId });
  } catch {
    return {
      stage: "finalize_failed",
      message: FINALIZATION_INTERRUPTED_MESSAGE,
      intakeId,
    };
  }

  if (result.success) {
    return {
      stage: "complete",
      message: result.message,
    };
  }

  if (result.retryable) {
    return {
      stage: "finalize_failed",
      message: result.message,
      intakeId,
    };
  }

  if (result.mayAbandon) {
    try {
      await dependencies.abandon({ intakeId });
    } catch {
      // Best effort only.
    }
  }

  return {
    stage: "failed",
    message: result.message,
  };
}

export async function uploadReservedArtworkFile(
  bucket: string,
  objectPath: string,
  file: File,
  client: BrowserStorageClient = createClient(),
) {
  const { error } = await client.storage.from(bucket).upload(objectPath, file, {
    contentType: file.type,
    upsert: false,
  });
  return { error };
}

function productionDependencies(): ArtworkUploadDependencies {
  return {
    reserve: reserveArtworkAssetUpload,
    finalize: finalizeArtworkAssetUpload,
    abandon: abandonArtworkAssetUpload,
    upload: uploadReservedArtworkFile,
  };
}

export function ArtworkAssetUploadForm({
  placementId,
  campaignName,
  advertiserName,
  artworkStatus,
  requirementSummary,
  requiredAssetCount,
}: ArtworkAssetUploadFormProps) {
  const presentationId = useId();
  const headingId = `${presentationId}-heading`;
  const roleId = `${presentationId}-asset-role`;
  const roleHelpId = `${presentationId}-asset-role-help`;
  const roleErrorId = `${presentationId}-asset-role-error`;
  const fileId = `${presentationId}-file`;
  const fileHelpId = `${presentationId}-file-help`;
  const fileErrorId = `${presentationId}-file-error`;
  const statusId = `${presentationId}-status`;
  const fileInputRef = useRef<HTMLInputElement>(null);
  const operationActiveRef = useRef(false);
  const [stage, setStage] = useState<ArtworkUploadStage>("idle");
  const [assetRole, setAssetRole] = useState("");
  const [roleError, setRoleError] = useState<string | null>(null);
  const [fileError, setFileError] = useState<string | null>(null);
  const [message, setMessage] = useState<string | null>(null);
  const [retryIntakeId, setRetryIntakeId] = useState<string | null>(null);
  const active = ["reserving", "uploading", "finalizing"].includes(stage);

  function clearFileInput() {
    if (fileInputRef.current) fileInputRef.current.value = "";
  }

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (active || operationActiveRef.current) return;

    const normalizedRole = assetRole.trim();
    const roleIsValid = /^[a-z][a-z0-9_]{0,79}$/.test(normalizedRole);
    const file = fileInputRef.current?.files?.[0] ?? null;
    const nextFileError = validateArtworkFile(file);

    setRoleError(
      roleIsValid ? null : "Use lowercase letters, numbers, and underscores.",
    );
    setFileError(nextFileError);
    setMessage(null);
    setRetryIntakeId(null);

    if (!roleIsValid || nextFileError || !file) {
      setStage("failed");
      return;
    }

    operationActiveRef.current = true;
    const result = await orchestrateArtworkAssetUpload(
      {
        placementId,
        assetRole: normalizedRole,
        file,
      },
      productionDependencies(),
      setStage,
    ).finally(() => {
      operationActiveRef.current = false;
    });

    if (result.stage === "finalize_failed") {
      clearFileInput();
      setRetryIntakeId(result.intakeId);
    } else {
      clearFileInput();
      setAssetRole("");
    }

    setMessage(result.message);
    setStage(result.stage);
  }

  async function retryFinalization() {
    if (!retryIntakeId || active || operationActiveRef.current) return;

    operationActiveRef.current = true;
    setStage("finalizing");
    setMessage(null);
    const intakeId = retryIntakeId;
    const result = await retryArtworkAssetFinalization(intakeId, {
      finalize: finalizeArtworkAssetUpload,
      abandon: abandonArtworkAssetUpload,
    }).finally(() => {
      operationActiveRef.current = false;
    });

    if (result.stage === "complete") {
      setRetryIntakeId(null);
      setAssetRole("");
      setMessage(result.message);
      setStage("complete");
      return;
    }

    if (result.stage === "finalize_failed") {
      setMessage(result.message);
      setStage("finalize_failed");
      return;
    }

    setRetryIntakeId(null);
    setAssetRole("");
    setMessage(result.message);
    setStage("failed");
  }

  const stageMessage = artworkUploadStageMessage(stage, message);

  return (
    <form
      onSubmit={submit}
      aria-labelledby={headingId}
      className="w-full space-y-4 rounded-xl border border-red-200 bg-red-50 p-4"
      noValidate
    >
      <div>
        <p className="text-xs font-bold uppercase tracking-[0.16em] text-red-700">
          Secure artwork intake
        </p>
        <h4 id={headingId} className="mt-1 text-base font-bold text-slate-950">
          Upload artwork asset for {campaignName}
        </h4>
        <p className="text-sm text-slate-600">
          {advertiserName} · Current status: {artworkStatus}
        </p>
        {requirementSummary && (
          <p className="mt-2 text-sm text-slate-700">
            <span className="font-semibold">Requirement:</span>{" "}
            {requirementSummary}
          </p>
        )}
        {requiredAssetCount !== undefined && (
          <p className="text-xs text-slate-600">
            Requested asset count: {requiredAssetCount}
          </p>
        )}
      </div>

      <label
        htmlFor={roleId}
        className="grid gap-1.5 text-sm font-semibold text-slate-900"
      >
        Asset role
        <input
          id={roleId}
          name="assetRole"
          type="text"
          required
          maxLength={80}
          pattern="[a-z][a-z0-9_]{0,79}"
          value={assetRole}
          onChange={(event) => setAssetRole(event.target.value)}
          disabled={active || stage === "finalize_failed"}
          aria-invalid={Boolean(roleError)}
          aria-describedby={`${roleHelpId}${roleError ? ` ${roleErrorId}` : ""}`}
          className={`rounded-lg border bg-white px-3 py-2.5 font-normal ${
            roleError ? "border-red-600" : "border-slate-300"
          }`}
        />
        <span id={roleHelpId} className="text-xs font-normal text-slate-600">
          Use a descriptive role such as front_panel or logo.
        </span>
        {roleError && (
          <span id={roleErrorId} className="text-xs font-normal text-red-700">
            {roleError}
          </span>
        )}
      </label>

      <label
        htmlFor={fileId}
        className="grid gap-1.5 text-sm font-semibold text-slate-900"
      >
        Artwork file
        <input
          ref={fileInputRef}
          id={fileId}
          name="artworkFile"
          type="file"
          accept={FILE_ACCEPT}
          multiple={false}
          required
          disabled={active || stage === "finalize_failed"}
          aria-invalid={Boolean(fileError)}
          aria-describedby={`${fileHelpId}${fileError ? ` ${fileErrorId}` : ""}`}
          className={`rounded-lg border bg-white px-3 py-2.5 font-normal ${
            fileError ? "border-red-600" : "border-slate-300"
          }`}
        />
        <span id={fileHelpId} className="text-xs font-normal text-slate-600">
          One PNG, JPEG, WebP, or PDF file, up to 100 MiB. SVG files are not
          supported in browser uploads.
        </span>
        {fileError && (
          <span id={fileErrorId} className="text-xs font-normal text-red-700">
            {fileError}
          </span>
        )}
      </label>

      <div
        id={statusId}
        role={stage === "failed" || stage === "finalize_failed" ? "alert" : "status"}
        aria-live="polite"
        className="min-h-6 text-sm text-slate-700"
      >
        {stageMessage}
      </div>

      <div className="flex flex-wrap gap-3">
        <button
          type="submit"
          disabled={active || stage === "finalize_failed"}
          aria-disabled={active || stage === "finalize_failed"}
          className="rounded-lg bg-red-700 px-4 py-2.5 text-sm font-bold text-white disabled:opacity-60"
        >
          {active ? "Upload in progress..." : "Upload artwork asset"}
        </button>
        {stage === "finalize_failed" && (
          <button
            type="button"
            onClick={retryFinalization}
            className="rounded-lg border border-red-700 bg-white px-4 py-2.5 text-sm font-bold text-red-800"
          >
            Retry verification
          </button>
        )}
      </div>
    </form>
  );
}

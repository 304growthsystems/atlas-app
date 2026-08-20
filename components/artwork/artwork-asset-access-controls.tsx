"use client";

import { useId, useRef, useState } from "react";
import { createArtworkAssetAccess } from "@/app/actions";
import {
  acceptedArtworkAssetMimeTypes,
  inlineSafeArtworkMimeTypes,
  type ArtworkAssetAccessMode,
} from "@/lib/artwork-asset-access";

export type ArtworkAssetAccessControlsProps = {
  placementId: string;
  artworkAssetId: string;
  filename: string;
  mimeType: string;
};

type AccessState = {
  stage: "idle" | "requesting" | "complete" | "failed";
  message: string;
};

const GENERIC_OPEN_FAILURE =
  "The secure artwork link could not be opened. Please try again.";

export function ArtworkAssetAccessControls({
  placementId,
  artworkAssetId,
  filename,
  mimeType,
}: ArtworkAssetAccessControlsProps) {
  const titleId = useId();
  const statusId = useId();
  const operationLock = useRef(false);
  const [state, setState] = useState<AccessState>({
    stage: "idle",
    message: "",
  });
  const acceptedMimeTypes = acceptedArtworkAssetMimeTypes as readonly string[];
  const inlineMimeTypes = inlineSafeArtworkMimeTypes as readonly string[];

  if (!acceptedMimeTypes.includes(mimeType)) return null;

  async function requestAccess(accessMode: ArtworkAssetAccessMode) {
    if (operationLock.current) return;
    operationLock.current = true;
    setState({
      stage: "requesting",
      message: "Creating secure artwork link...",
    });

    try {
      const result = await createArtworkAssetAccess({
        placementId,
        artworkAssetId,
        accessMode,
      });

      if (!result.ok) {
        setState({ stage: "failed", message: result.message });
        return;
      }

      if (
        !["inline", "download"].includes(result.effectiveAccessMode)
        || (
          result.effectiveAccessMode === "inline"
          && !inlineMimeTypes.includes(mimeType)
        )
      ) {
        throw new Error("INVALID_SECURE_ARTWORK_ACCESS_MODE");
      }

      openTransientSecureUrl(result.url);
      setState({
        stage: "complete",
        message:
          result.effectiveAccessMode === "download"
            ? "Secure artwork download requested."
            : "Secure artwork link opened.",
      });
    } catch {
      setState({ stage: "failed", message: GENERIC_OPEN_FAILURE });
    } finally {
      operationLock.current = false;
    }
  }

  const isRequesting = state.stage === "requesting";

  return (
    <div
      role="group"
      aria-labelledby={titleId}
      className="mt-3 rounded-lg border border-slate-200 bg-slate-50 p-3"
    >
      <p id={titleId} className="text-xs font-bold text-slate-700">
        Secure access for {filename}
      </p>
      <div className="mt-2 flex flex-wrap gap-2">
        {inlineMimeTypes.includes(mimeType) && (
          <button
            type="button"
            disabled={isRequesting}
            onClick={() => requestAccess("inline")}
            className="rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm font-bold text-slate-800 disabled:cursor-not-allowed disabled:opacity-60"
          >
            View {filename} securely
          </button>
        )}
        <button
          type="button"
          disabled={isRequesting}
          onClick={() => requestAccess("download")}
          className="rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm font-bold text-slate-800 disabled:cursor-not-allowed disabled:opacity-60"
        >
          Download {filename} securely
        </button>
      </div>
      <p
        id={statusId}
        role="status"
        aria-live="polite"
        className="mt-2 min-h-5 text-sm text-slate-700"
      >
        {state.message}
      </p>
    </div>
  );
}

function openTransientSecureUrl(value: unknown): void {
  if (typeof value !== "string") {
    throw new Error("INVALID_SECURE_ARTWORK_URL");
  }

  let parsed: URL;
  try {
    parsed = new URL(value);
  } catch {
    throw new Error("INVALID_SECURE_ARTWORK_URL");
  }

  const loopbackHosts = ["localhost", "127.0.0.1", "[::1]"];
  const isLocalLoopbackHttp =
    parsed.protocol === "http:"
    && loopbackHosts.includes(parsed.hostname)
    && window.location.protocol === "http:"
    && loopbackHosts.includes(window.location.hostname);
  if (parsed.protocol !== "https:" && !isLocalLoopbackHttp) {
    throw new Error("INVALID_SECURE_ARTWORK_URL");
  }
  if (parsed.username !== "" || parsed.password !== "") {
    throw new Error("INVALID_SECURE_ARTWORK_URL");
  }

  let anchor: HTMLAnchorElement | null = null;
  try {
    anchor = document.createElement("a");
    anchor.href = parsed.href;
    anchor.target = "_blank";
    anchor.rel = "noopener noreferrer";
    anchor.referrerPolicy = "no-referrer";
    document.body.append(anchor);
    anchor.click();
  } finally {
    if (anchor) removeTransientAnchor(anchor);
  }
}

function removeTransientAnchor(anchor: HTMLAnchorElement): void {
  try {
    anchor.remove();
  } catch {
    try {
      anchor.parentNode?.removeChild(anchor);
    } catch {
      try {
        anchor.removeAttribute("href");
        anchor.parentNode?.removeChild(anchor);
      } catch {
        throw new Error("SECURE_ARTWORK_LINK_CLEANUP_FAILED");
      }
    }
  }

  if (anchor.isConnected) {
    anchor.removeAttribute("href");
    throw new Error("SECURE_ARTWORK_LINK_CLEANUP_FAILED");
  }
}

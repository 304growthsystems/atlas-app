"use server";

import { revalidatePath } from "next/cache";

import {
  TRUSTED_WEBSITE_SCHEMA_VERSION,
  isCanonicalEd25519PublicKey,
  type TrustedWebsiteSource,
  type TrustedWebsiteSourceClient,
  type TrustedWebsiteSourceTarget,
} from "@/lib/trusted-website-source-provisioning";
import { createClient } from "@/lib/supabase/server";
import { hasExactOwnDataKeys, isCanonicalUuid, type ActionState } from "@/lib/validation";

const SOURCE_KEY = /^wli1_[0-9a-f]{64}$/u;
const SAFE_TEXT = /^[^<>\u0000-\u001f\u007f-\u009f]+$/u;

export type TrustedWebsiteSourceActionState = ActionState & { sourceKey?: string };

function selection<T>(value: FormDataEntryValue | null, values: readonly T[]): T | null {
  if (typeof value !== "string" || !/^\d{1,3}$/u.test(value)) return null;
  return values[Number(value)] ?? null;
}

function normalized(value: FormDataEntryValue | null, max: number, optional = false): string | null {
  if (typeof value !== "string") return optional ? null : "";
  const result = value.normalize("NFKC").trim();
  if (optional && result === "") return null;
  return [...result].length >= 1 && [...result].length <= max && SAFE_TEXT.test(result)
    ? result : "";
}

function safeMessage(error: unknown): string {
  const message = typeof error === "object" && error !== null && "message" in error
    ? String(error.message) : "";
  if (message.includes("TRUSTED_SOURCE_ROUTING_STALE")
    || message.includes("TRUSTED_SOURCE_CLIENT_STALE")) {
    return "The selected Client or routing owner changed. Refresh and try again.";
  }
  if (message.includes("TRUSTED_SOURCE_CONFIGURATION_STALE")) {
    return "That source changed. Refresh before reconfiguring it.";
  }
  if (message.includes("TRUSTED_SOURCE_TARGET_IMMUTABLE")) {
    return "An existing source cannot move to another Organization. Create a new source instead.";
  }
  if (message.includes("TRUSTED_SOURCE_ALREADY_EXISTS")) {
    return "That external Site and form already have a source for this Organization.";
  }
  if (message.includes("TRUSTED_SOURCE_OPERATION_CONFLICT")) {
    return "This request no longer matches the original source action. Refresh and try again.";
  }
  if (message.includes("TRUSTED_SOURCE_PUBLIC_KEY_INVALID")) {
    return "Enter the canonical Base64 raw 32-byte Ed25519 public key.";
  }
  return "The trusted Website source could not be configured. Refresh and try again.";
}

function logFailure(error: unknown): void {
  const code = typeof error === "object" && error !== null && "code" in error
    && /^[A-Z0-9_]{1,20}$/u.test(String(error.code)) ? String(error.code) : "UNEXPECTED";
  console.error("Trusted Website source configuration failed", { code });
}

export async function configureTrustedWebsiteSource(
  operationId: string,
  targets: readonly TrustedWebsiteSourceTarget[],
  clients: readonly TrustedWebsiteSourceClient[],
  sources: readonly TrustedWebsiteSource[],
  _: TrustedWebsiteSourceActionState,
  formData: FormData,
): Promise<TrustedWebsiteSourceActionState> {
  const mode = formData.get("mode");
  const target = selection(formData.get("targetIndex"), targets);
  const clientValue = formData.get("clientIndex");
  const client = clientValue === "" ? null : selection(clientValue, clients);
  const source = mode === "update" ? selection(formData.get("sourceIndex"), sources) : null;
  const systemReference = normalized(formData.get("externalSystemReference"), 120);
  const siteReference = normalized(formData.get("externalSiteReference"), 160);
  const formReference = normalized(formData.get("externalFormReference"), 120, true);
  const label = normalized(formData.get("sourceLabel"), 80);
  const publicKey = formData.get("verificationPublicKey");
  const status = formData.get("status");
  const replayWindowSeconds = Number(formData.get("replayWindowSeconds"));
  const maxBodyBytes = Number(formData.get("maxBodyBytes"));
  const followUpDays = Number(formData.get("followUpDays"));
  if (!isCanonicalUuid(operationId) || operationId !== operationId.toLowerCase()
    || (mode !== "create" && mode !== "update") || !target
    || (clientValue !== "" && !client) || (mode === "update" && !source)
    || !systemReference || !siteReference || !label
    || typeof publicKey !== "string" || !isCanonicalEd25519PublicKey(publicKey)
    || (status !== "active" && status !== "inactive")
    || !Number.isInteger(replayWindowSeconds) || replayWindowSeconds < 60 || replayWindowSeconds > 900
    || !Number.isInteger(maxBodyBytes) || maxBodyBytes < 1024 || maxBodyBytes > 32768
    || !Number.isInteger(followUpDays) || followUpDays < 0 || followUpDays > 30) {
    return { message: "Review the trusted Website source configuration." };
  }
  try {
    const supabase = await createClient();
    const result = await (supabase as unknown as {
      rpc: (name: string, args: Record<string, unknown>) => Promise<{ data: unknown; error: unknown }>;
    }).rpc("configure_trusted_website_lead_source", {
      p_mode: mode,
      p_source_control_key: source?.controlKey ?? null,
      p_expected_version: source?.version ?? null,
      p_target_key: target.key,
      p_client_key: client?.key ?? null,
      p_external_system_reference: systemReference,
      p_external_site_reference: siteReference,
      p_external_form_reference: formReference,
      p_source_label: label,
      p_accepted_schema_version: TRUSTED_WEBSITE_SCHEMA_VERSION,
      p_verification_public_key_base64: publicKey,
      p_status: status,
      p_replay_window_seconds: replayWindowSeconds,
      p_max_body_bytes: maxBodyBytes,
      p_follow_up_days: followUpDays,
      p_operation_id: operationId,
    });
    const row = Array.isArray(result.data) ? result.data[0] : null;
    if (result.error || !Array.isArray(result.data) || result.data.length !== 1 || !hasExactOwnDataKeys(row, [
      "source_key", "source_label", "source_status", "verification_key_fingerprint",
      "source_version", "replayed",
    ]) || (row.source_key !== null && (typeof row.source_key !== "string" || !SOURCE_KEY.test(row.source_key)))
      || typeof row.source_label !== "string"
      || (row.source_status !== "active" && row.source_status !== "inactive")
      || typeof row.verification_key_fingerprint !== "string"
      || !/^sha256:[0-9a-f]{16}$/u.test(row.verification_key_fingerprint)
      || !Number.isInteger(row.source_version) || typeof row.replayed !== "boolean") {
      logFailure(result.error);
      return { message: safeMessage(result.error) };
    }
    revalidatePath("/managed-clients");
    if (row.replayed) {
      return { success: true, message: "This exact source configuration was already completed. Refresh to see its current readiness." };
    }
    return {
      success: true,
      message: row.source_key
        ? "Source configured. Atlas has not configured Sites Studio production delivery. Transfer this source key securely; Atlas will not show it again."
        : "Source reconfigured. Sites Studio production delivery remains an external, human-gated step.",
      sourceKey: row.source_key ?? undefined,
    };
  } catch (error) {
    logFailure(error);
    return { message: safeMessage(error) };
  }
}

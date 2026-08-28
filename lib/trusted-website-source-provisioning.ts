import "server-only";

import { hasExactOwnDataKeys } from "@/lib/validation";

const CONTROL_KEY = /^tsp1_[0-9a-f]{64}$/u;
const SAFE_TEXT = /^[^<>\u0000-\u001f\u007f-\u009f]+$/u;
const FINGERPRINT = /^sha256:[0-9a-f]{16}$/u;
const UUID = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/iu;

export const TRUSTED_WEBSITE_SCHEMA_VERSION = "atlas.website-lead.v1";

export type TrustedWebsiteSourceTarget = {
  key: string;
  organizationName: string;
  routingOwnerName: string;
};

export type TrustedWebsiteSourceClient = {
  key: string;
  organizationName: string;
  clientName: string;
};

export type TrustedWebsiteSource = {
  controlKey: string;
  organizationName: string;
  clientName: string | null;
  label: string;
  externalSystemReference: string;
  externalSiteReference: string;
  externalFormReference: string | null;
  acceptedSchemaVersion: string;
  verificationKeyFingerprint: string;
  status: "active" | "inactive";
  replayWindowSeconds: number;
  maxBodyBytes: number;
  followUpDays: number;
  routingOwnerName: string;
  routingOwnerEligible: boolean;
  lastAcceptedSubmissionAt: string | null;
  lastSafeFailureCategory: string | null;
  lastSafeFailureAt: string | null;
  version: number;
};

export type TrustedWebsiteSourceWorkspace = {
  targets: TrustedWebsiteSourceTarget[];
  clients: TrustedWebsiteSourceClient[];
  sources: TrustedWebsiteSource[];
};

type RpcClient = {
  rpc: (name: string, args?: Record<string, unknown>) => PromiseLike<{
    data: unknown;
    error: unknown;
  }>;
};

export class TrustedWebsiteSourceQueryError extends Error {
  constructor() {
    super("TRUSTED_WEBSITE_SOURCE_QUERY_FAILED");
    this.name = "TrustedWebsiteSourceQueryError";
  }
}

function safeText(value: unknown, max: number, fallback: string): string {
  if (typeof value !== "string") return fallback;
  const normalized = value.normalize("NFKC").trim();
  return [...normalized].length >= 1 && [...normalized].length <= max
    && SAFE_TEXT.test(normalized) && !UUID.test(normalized)
    ? normalized
    : fallback;
}

function nullableText(value: unknown, max: number): string | null {
  return value === null ? null : safeText(value, max, "Not available");
}

function timestamp(value: unknown): string | null {
  return value === null ? null
    : typeof value === "string" && Number.isFinite(Date.parse(value))
      ? value
      : null;
}

function rows(result: { data: unknown; error: unknown }, limit: number): unknown[] {
  if (result.error || !Array.isArray(result.data) || result.data.length > limit) {
    throw new TrustedWebsiteSourceQueryError();
  }
  return result.data;
}

export async function loadTrustedWebsiteSourceWorkspace(
  supabase: RpcClient,
): Promise<TrustedWebsiteSourceWorkspace | null> {
  const [targetResult, clientResult, sourceResult] = await Promise.all([
    supabase.rpc("get_trusted_website_source_target_candidates"),
    supabase.rpc("get_trusted_website_source_client_candidates"),
    supabase.rpc("get_trusted_website_source_workspace"),
  ]);
  if (targetResult.error) return null;
  const targetRows = rows(targetResult, 200);
  const clientRows = rows(clientResult, 500);
  const sourceRows = rows(sourceResult, 500);
  return {
    targets: targetRows.map((row, index) => {
      if (!hasExactOwnDataKeys(row, ["target_key", "organization_name", "routing_owner_name"])
        || typeof row.target_key !== "string" || !CONTROL_KEY.test(row.target_key)) {
        throw new TrustedWebsiteSourceQueryError();
      }
      return {
        key: row.target_key,
        organizationName: safeText(row.organization_name, 160, `Managed Organization ${index + 1}`),
        routingOwnerName: safeText(row.routing_owner_name, 160, "Routing owner"),
      };
    }),
    clients: clientRows.map((row, index) => {
      if (!hasExactOwnDataKeys(row, ["client_key", "organization_name", "client_name"])
        || typeof row.client_key !== "string" || !CONTROL_KEY.test(row.client_key)) {
        throw new TrustedWebsiteSourceQueryError();
      }
      return {
        key: row.client_key,
        organizationName: safeText(row.organization_name, 160, `Managed Organization ${index + 1}`),
        clientName: safeText(row.client_name, 160, `Client ${index + 1}`),
      };
    }),
    sources: sourceRows.map((row, index) => {
      if (!hasExactOwnDataKeys(row, [
        "source_control_key", "organization_name", "client_name", "source_label",
        "external_system_reference", "external_site_reference", "external_form_reference",
        "accepted_schema_version", "verification_key_fingerprint", "source_status",
        "replay_window_seconds", "max_body_bytes", "follow_up_days",
        "routing_owner_name", "routing_owner_eligible", "last_accepted_submission_at",
        "last_safe_failure_category", "last_safe_failure_at", "source_version",
      ]) || typeof row.source_control_key !== "string" || !CONTROL_KEY.test(row.source_control_key)
        || row.accepted_schema_version !== TRUSTED_WEBSITE_SCHEMA_VERSION
        || typeof row.verification_key_fingerprint !== "string"
        || !FINGERPRINT.test(row.verification_key_fingerprint)
        || (row.source_status !== "active" && row.source_status !== "inactive")
        || !Number.isInteger(row.replay_window_seconds)
        || !Number.isInteger(row.max_body_bytes)
        || !Number.isInteger(row.follow_up_days)
        || typeof row.routing_owner_eligible !== "boolean"
        || !Number.isInteger(row.source_version) || Number(row.source_version) < 1) {
        throw new TrustedWebsiteSourceQueryError();
      }
      return {
        controlKey: row.source_control_key,
        organizationName: safeText(row.organization_name, 160, `Managed Organization ${index + 1}`),
        clientName: nullableText(row.client_name, 160),
        label: safeText(row.source_label, 80, `Website source ${index + 1}`),
        externalSystemReference: safeText(row.external_system_reference, 120, "External system"),
        externalSiteReference: safeText(row.external_site_reference, 160, "External Site"),
        externalFormReference: nullableText(row.external_form_reference, 120),
        acceptedSchemaVersion: row.accepted_schema_version,
        verificationKeyFingerprint: row.verification_key_fingerprint,
        status: row.source_status,
        replayWindowSeconds: Number(row.replay_window_seconds),
        maxBodyBytes: Number(row.max_body_bytes),
        followUpDays: Number(row.follow_up_days),
        routingOwnerName: safeText(row.routing_owner_name, 160, "Routing owner"),
        routingOwnerEligible: row.routing_owner_eligible,
        lastAcceptedSubmissionAt: timestamp(row.last_accepted_submission_at),
        lastSafeFailureCategory: row.last_safe_failure_category === null
          ? null : safeText(row.last_safe_failure_category, 40, "temporary_failure"),
        lastSafeFailureAt: timestamp(row.last_safe_failure_at),
        version: Number(row.source_version),
      };
    }),
  };
}

export function isCanonicalEd25519PublicKey(value: string): boolean {
  if (!/^[A-Za-z0-9+/]{43}=$/u.test(value)) return false;
  const decoded = Buffer.from(value, "base64");
  return decoded.byteLength === 32 && decoded.toString("base64") === value;
}

export function trustedWebsiteFailureLabel(value: string | null): string {
  if (value === null) return "No verified-source failure recorded";
  return ({
    invalid_payload: "Signed payload rejected",
    unsupported_schema: "Signed schema rejected",
    replay_conflict: "Changed submission replay rejected",
    routing_unavailable: "Routing owner unavailable",
    temporary_failure: "Temporary intake failure",
  } as Record<string, string>)[value] ?? "Temporary intake failure";
}

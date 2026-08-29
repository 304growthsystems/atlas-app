import "server-only";

import { createClient } from "@supabase/supabase-js";

export const HOSTED_PREVIEW_RELEASE_ID = "atlas-controlled-pilot-preview-v1";
export const HOSTED_PREVIEW_SCHEMA_VERSION = "202609120001";

export type HostedPreviewCheckState = "ready" | "blocked" | "not_required";

export type HostedPreviewReadiness = {
  releaseId: typeof HOSTED_PREVIEW_RELEASE_ID;
  schemaVersion: typeof HOSTED_PREVIEW_SCHEMA_VERSION;
  environment: "local_development" | "hosted_preview" | "unknown";
  state: "local_development_ready" | "hosted_preview_ready" | "blocked";
  productionState: "configuration_incomplete";
  notificationDelivery: "in_app_only";
  checks: Array<{
    code: string;
    state: HostedPreviewCheckState;
    detail: string;
  }>;
};

type ReleaseContractDependencies = {
  loadSchemaContract: (input: {
    supabaseUrl: string;
    serviceRoleKey: string;
  }) => Promise<unknown>;
};

const CONTRACT_KEYS = [
  "release_id",
  "schema_version",
  "contract_complete",
  "trusted_intake_available",
  "notifications_in_app_only",
  "production_configuration_complete",
] as const;
const LOOPBACK = new Set(["127.0.0.1", "localhost", "::1"]);
const REVISION = /^[0-9a-f]{40}$/u;
const SAFE_OWNER = /^[^<>\p{Cc}\p{Cf}]{2,120}$/u;

function exact(value: unknown, keys: readonly string[]): value is Record<string, unknown> {
  if (typeof value !== "object" || value === null || Array.isArray(value)
    || Reflect.ownKeys(value).length !== keys.length
    || !keys.every((key) => Object.prototype.hasOwnProperty.call(value, key))) {
    return false;
  }
  const descriptors = Object.getOwnPropertyDescriptors(value);
  return keys.every((key) => descriptors[key]?.enumerable === true
    && !("get" in descriptors[key] || "set" in descriptors[key]));
}

function canonicalOrigin(value: string | undefined, local: boolean): string | null {
  if (!value || value !== value.trim()) return null;
  try {
    const url = new URL(value);
    if (url.username || url.password || url.search || url.hash || url.pathname !== "/") return null;
    if (local) {
      if (!["http:", "https:"].includes(url.protocol) || !LOOPBACK.has(url.hostname)) return null;
    } else if (url.protocol !== "https:") {
      return null;
    }
    return url.origin;
  } catch {
    return null;
  }
}

function configuredSecret(value: string | undefined): boolean {
  return typeof value === "string" && value === value.trim()
    && value.length >= 20 && !/\s/u.test(value);
}

function parseContract(value: unknown): boolean {
  if (!Array.isArray(value) || value.length !== 1 || !exact(value[0], CONTRACT_KEYS)) return false;
  const row = value[0];
  return row.release_id === HOSTED_PREVIEW_RELEASE_ID
    && row.schema_version === HOSTED_PREVIEW_SCHEMA_VERSION
    && row.contract_complete === true
    && row.trusted_intake_available === true
    && row.notifications_in_app_only === true
    && row.production_configuration_complete === false;
}

export const hostedPreviewReleaseDependencies: ReleaseContractDependencies = {
  async loadSchemaContract({ supabaseUrl, serviceRoleKey }) {
    const client = createClient(supabaseUrl, serviceRoleKey, {
      auth: { autoRefreshToken: false, detectSessionInUrl: false, persistSession: false },
    });
    const { data, error } = await client.rpc("get_hosted_preview_release_contract");
    if (error) throw new Error("HOSTED_PREVIEW_SCHEMA_UNAVAILABLE");
    return data;
  },
};

export async function evaluateHostedPreviewReadiness(
  environment: Record<string, string | undefined> = process.env,
  dependencies: ReleaseContractDependencies = hostedPreviewReleaseDependencies,
  expectedRevision?: string,
): Promise<HostedPreviewReadiness> {
  const checks: HostedPreviewReadiness["checks"] = [];
  const add = (code: string, state: HostedPreviewCheckState, detail: string) => {
    checks.push({ code, state, detail });
  };
  const releaseEnvironment = environment.ATLAS_RELEASE_ENVIRONMENT;
  const local = releaseEnvironment === "local";
  const hosted = releaseEnvironment === "hosted-preview";
  add("release_environment", local || hosted ? "ready" : "blocked",
    local || hosted ? "Release environment is explicitly classified."
      : "Set the supported release environment classification.");

  const appOrigin = canonicalOrigin(environment.APP_URL, local);
  add("application_origin", appOrigin ? "ready" : "blocked",
    appOrigin ? "Application origin is canonical for this environment."
      : "Configure a canonical secure application origin.");
  const supabaseOrigin = canonicalOrigin(environment.NEXT_PUBLIC_SUPABASE_URL, local);
  add("supabase_origin", supabaseOrigin ? "ready" : "blocked",
    supabaseOrigin ? "Supabase origin is canonical for this environment."
      : "Configure a canonical secure Supabase origin.");

  const publishableReady = configuredSecret(environment.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY);
  const serviceRoleReady = configuredSecret(environment.SUPABASE_SERVICE_ROLE_KEY)
    && environment.SUPABASE_SERVICE_ROLE_KEY !== environment.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;
  add("publishable_key", publishableReady ? "ready" : "blocked",
    publishableReady ? "Public Supabase key is configured."
      : "Configure the public Supabase key.");
  add("service_role", serviceRoleReady ? "ready" : "blocked",
    serviceRoleReady ? "Server-only service-role access is configured."
      : "Configure a distinct server-only service-role key.");

  const redirects = (environment.ATLAS_AUTH_REDIRECT_URLS ?? "")
    .split(",").map((value) => value.trim()).filter(Boolean);
  const callback = appOrigin ? `${appOrigin}/auth/callback` : null;
  const redirectsReady = callback !== null && redirects.includes(callback)
    && redirects.every((value) => {
      try {
        const url = new URL(value);
        return !url.username && !url.password && !url.search && !url.hash
          && (local ? LOOPBACK.has(url.hostname) : url.protocol === "https:");
      } catch {
        return false;
      }
    }) && environment.ATLAS_AUTH_REDIRECTS_VERIFIED === "true";
  add("auth_redirects", redirectsReady ? "ready" : "blocked",
    redirectsReady ? "Auth callback allow-list compatibility is confirmed."
      : "Configure and verify the exact Auth callback allow-list.");

  const intakeMode = environment.ATLAS_TRUSTED_INTAKE_ENABLED;
  const intakeExpected = appOrigin ? `${appOrigin}/api/trusted-intake/website-leads` : null;
  const intakeReady = intakeMode === "false" || (intakeMode === "true"
    && environment.ATLAS_TRUSTED_INTAKE_PUBLIC_URL === intakeExpected);
  add("trusted_intake", intakeReady ? (intakeMode === "false" ? "not_required" : "ready") : "blocked",
    intakeReady ? (intakeMode === "false" ? "Trusted intake is explicitly disabled."
      : "Trusted intake uses the exact application endpoint.")
      : "Configure or explicitly disable the trusted-intake endpoint.");

  const notificationReady = environment.ATLAS_NOTIFICATION_DELIVERY_MODE === "in_app_only";
  add("notification_delivery", notificationReady ? "ready" : "blocked",
    notificationReady ? "Notifications remain in-app only."
      : "Set notification delivery to the supported in-app-only mode.");
  const productionClaimReady = environment.ATLAS_PRODUCTION_READY_CLAIM === "false";
  add("production_claim", productionClaimReady ? "ready" : "blocked",
    productionClaimReady ? "Production readiness is explicitly withheld."
      : "Production readiness must remain explicitly incomplete.");

  const hostedOnly = (code: string, ready: boolean, detail: string, blocked: string) => {
    add(code, local ? "not_required" : ready ? "ready" : "blocked", local
      ? "This control is not required for local development." : ready ? detail : blocked);
  };
  hostedOnly("private_access", environment.ATLAS_PREVIEW_ACCESS_MODE === "private",
    "Preview access is restricted to the controlled audience.",
    "Configure private preview access.");
  hostedOnly("tls", environment.ATLAS_PREVIEW_TLS_VERIFIED === "true",
    "Preview TLS is explicitly verified.", "Verify preview TLS.");
  hostedOnly("monitoring", ["provider_healthcheck", "external_healthcheck"]
    .includes(environment.ATLAS_PREVIEW_MONITORING_MODE ?? ""),
  "A supported preview health monitor is assigned.", "Configure preview health monitoring.");
  hostedOnly("reset_policy", ["disposable_reset", "provider_backup"]
    .includes(environment.ATLAS_PREVIEW_RESET_POLICY ?? ""),
  "A bounded preview recovery policy is selected.", "Select a preview recovery policy.");
  const incidentOwner = environment.ATLAS_PREVIEW_INCIDENT_OWNER;
  hostedOnly("incident_owner", typeof incidentOwner === "string"
    && incidentOwner === incidentOwner.normalize("NFKC").trim() && SAFE_OWNER.test(incidentOwner),
  "A preview incident owner is assigned.", "Assign a safe preview incident owner label.");
  const revision = environment.ATLAS_RELEASE_REVISION;
  const providerRevision = environment.ATLAS_PROVIDER_DEPLOYMENT_REVISION;
  hostedOnly("release_revision", typeof revision === "string" && REVISION.test(revision)
    && providerRevision === revision
    && (expectedRevision === undefined || revision === expectedRevision),
  "Configured and provider deployment revisions match exactly.",
  "Configure matching release and provider deployment revisions.");

  let schemaReady = false;
  if (supabaseOrigin && serviceRoleReady) {
    try {
      schemaReady = parseContract(await dependencies.loadSchemaContract({
        supabaseUrl: supabaseOrigin,
        serviceRoleKey: environment.SUPABASE_SERVICE_ROLE_KEY as string,
      }));
    } catch {
      schemaReady = false;
    }
  }
  add("schema_contract", schemaReady ? "ready" : "blocked",
    schemaReady ? "Supabase connectivity, service-role access, and release schema are verified."
      : "Release schema and server-only connectivity could not be verified.");
  add("background_workers", "not_required",
    "Controlled Pilot V1 has no scheduler or background-worker dependency.");

  const blocked = checks.some((check) => check.state === "blocked");
  return {
    releaseId: HOSTED_PREVIEW_RELEASE_ID,
    schemaVersion: HOSTED_PREVIEW_SCHEMA_VERSION,
    environment: local ? "local_development" : hosted ? "hosted_preview" : "unknown",
    state: blocked ? "blocked" : local ? "local_development_ready" : "hosted_preview_ready",
    productionState: "configuration_incomplete",
    notificationDelivery: "in_app_only",
    checks,
  };
}

export function projectHostedPreviewHealth(readiness: HostedPreviewReadiness) {
  const ready = readiness.state !== "blocked";
  return {
    status: ready ? "ready" as const : "unavailable" as const,
    release: readiness.releaseId,
    environment: readiness.environment,
    notificationDelivery: "in_app_only" as const,
    productionReady: false as const,
  };
}

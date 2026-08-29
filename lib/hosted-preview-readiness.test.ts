import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

import {
  evaluateHostedPreviewReadiness,
  HOSTED_PREVIEW_RELEASE_ID,
  HOSTED_PREVIEW_SCHEMA_VERSION,
  projectHostedPreviewHealth,
} from "./hosted-preview-readiness";

const revision = "38695f357ed278fd58366369cf4daf96f462b97a";
const contract = [{
  release_id: HOSTED_PREVIEW_RELEASE_ID,
  schema_version: HOSTED_PREVIEW_SCHEMA_VERSION,
  contract_complete: true,
  trusted_intake_available: true,
  notifications_in_app_only: true,
  production_configuration_complete: false,
}];
const hostedEnvironment = {
  ATLAS_RELEASE_ENVIRONMENT: "hosted-preview",
  APP_URL: "https://pilot.atlas.example",
  NEXT_PUBLIC_SUPABASE_URL: "https://preview.supabase.example",
  NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: "publishable-preview-key-value",
  SUPABASE_SERVICE_ROLE_KEY: "service-role-preview-key-value",
  ATLAS_AUTH_REDIRECT_URLS: "https://pilot.atlas.example/auth/callback",
  ATLAS_AUTH_REDIRECTS_VERIFIED: "true",
  ATLAS_TRUSTED_INTAKE_ENABLED: "true",
  ATLAS_TRUSTED_INTAKE_PUBLIC_URL:
    "https://pilot.atlas.example/api/trusted-intake/website-leads",
  ATLAS_NOTIFICATION_DELIVERY_MODE: "in_app_only",
  ATLAS_PRODUCTION_READY_CLAIM: "false",
  ATLAS_PREVIEW_ACCESS_MODE: "private",
  ATLAS_PREVIEW_TLS_VERIFIED: "true",
  ATLAS_PREVIEW_MONITORING_MODE: "provider_healthcheck",
  ATLAS_PREVIEW_RESET_POLICY: "disposable_reset",
  ATLAS_PREVIEW_INCIDENT_OWNER: "304 pilot incident lead",
  ATLAS_RELEASE_REVISION: revision,
  ATLAS_PROVIDER_DEPLOYMENT_REVISION: revision,
};

describe("hosted-preview release readiness", () => {
  const loadSchemaContract = vi.fn();

  beforeEach(() => loadSchemaContract.mockReset().mockResolvedValue(contract));

  it("proves the exact private hosted-preview contract without claiming production", async () => {
    const result = await evaluateHostedPreviewReadiness(
      hostedEnvironment,
      { loadSchemaContract },
      revision,
    );
    expect(result).toMatchObject({
      releaseId: HOSTED_PREVIEW_RELEASE_ID,
      schemaVersion: HOSTED_PREVIEW_SCHEMA_VERSION,
      environment: "hosted_preview",
      state: "hosted_preview_ready",
      productionState: "configuration_incomplete",
      notificationDelivery: "in_app_only",
    });
    expect(result.checks.every((check) => check.state !== "blocked")).toBe(true);
    expect(loadSchemaContract).toHaveBeenCalledWith({
      supabaseUrl: "https://preview.supabase.example",
      serviceRoleKey: hostedEnvironment.SUPABASE_SERVICE_ROLE_KEY,
    });
  });

  it("supports local development without promoting preview-only controls", async () => {
    const result = await evaluateHostedPreviewReadiness({
      ...hostedEnvironment,
      ATLAS_RELEASE_ENVIRONMENT: "local",
      APP_URL: "http://127.0.0.1:3000",
      NEXT_PUBLIC_SUPABASE_URL: "http://127.0.0.1:54321",
      ATLAS_AUTH_REDIRECT_URLS: "http://127.0.0.1:3000/auth/callback",
      ATLAS_TRUSTED_INTAKE_PUBLIC_URL:
        "http://127.0.0.1:3000/api/trusted-intake/website-leads",
      ATLAS_PREVIEW_ACCESS_MODE: undefined,
      ATLAS_PREVIEW_TLS_VERIFIED: undefined,
      ATLAS_PREVIEW_MONITORING_MODE: undefined,
      ATLAS_PREVIEW_RESET_POLICY: undefined,
      ATLAS_PREVIEW_INCIDENT_OWNER: undefined,
      ATLAS_RELEASE_REVISION: undefined,
      ATLAS_PROVIDER_DEPLOYMENT_REVISION: undefined,
    }, { loadSchemaContract });
    expect(result.state).toBe("local_development_ready");
    expect(result.productionState).toBe("configuration_incomplete");
    expect(result.checks.filter((check) => [
      "private_access", "tls", "monitoring", "reset_policy",
      "incident_owner", "release_revision",
    ].includes(check.code)).every((check) => check.state === "not_required")).toBe(true);
  });

  it.each([
    ["insecure hosted app", { APP_URL: "http://pilot.atlas.example" }, "application_origin"],
    ["credentialed URL", { NEXT_PUBLIC_SUPABASE_URL: "https://user:pass@preview.example" }, "supabase_origin"],
    ["wrong callback", { ATLAS_AUTH_REDIRECT_URLS: "https://pilot.atlas.example/login" }, "auth_redirects"],
    ["wrong intake", { ATLAS_TRUSTED_INTAKE_PUBLIC_URL: "https://elsewhere.example/intake" }, "trusted_intake"],
    ["external delivery claim", { ATLAS_NOTIFICATION_DELIVERY_MODE: "email" }, "notification_delivery"],
    ["production claim", { ATLAS_PRODUCTION_READY_CLAIM: "true" }, "production_claim"],
    ["public access", { ATLAS_PREVIEW_ACCESS_MODE: "public" }, "private_access"],
    ["wrong revision", { ATLAS_RELEASE_REVISION: "a".repeat(40) }, "release_revision"],
    ["provider revision drift", {
      ATLAS_PROVIDER_DEPLOYMENT_REVISION: "b".repeat(40),
    }, "release_revision"],
  ])("blocks %s without returning configuration values", async (_label, override, code) => {
    const result = await evaluateHostedPreviewReadiness(
      { ...hostedEnvironment, ...override }, { loadSchemaContract }, revision,
    );
    expect(result.state).toBe("blocked");
    expect(result.checks.find((check) => check.code === code)?.state).toBe("blocked");
    const output = JSON.stringify(result);
    expect(output).not.toContain(hostedEnvironment.SUPABASE_SERVICE_ROLE_KEY);
    expect(output).not.toContain(hostedEnvironment.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY);
    expect(output).not.toContain("pilot.atlas.example");
  });

  it("treats disabled trusted intake as explicit non-applicability", async () => {
    const result = await evaluateHostedPreviewReadiness({
      ...hostedEnvironment,
      ATLAS_TRUSTED_INTAKE_ENABLED: "false",
      ATLAS_TRUSTED_INTAKE_PUBLIC_URL: undefined,
    }, { loadSchemaContract }, revision);
    expect(result.checks.find((check) => check.code === "trusted_intake")?.state)
      .toBe("not_required");
    expect(result.state).toBe("hosted_preview_ready");
  });

  it("fails closed when schema verification is unavailable", async () => {
    const result = await evaluateHostedPreviewReadiness(
      hostedEnvironment, {
        loadSchemaContract: async () => {
          throw new Error("SQLSTATE secret");
        },
      }, revision,
    );
    expect(result.state).toBe("blocked");
    expect(result.checks.find((check) => check.code === "schema_contract"))
      .toEqual({
        code: "schema_contract",
        state: "blocked",
        detail: "Release schema and server-only connectivity could not be verified.",
      });
    expect(JSON.stringify(result)).not.toContain("SQLSTATE");
  });

  it.each([
    ["extra field", [{ ...contract[0], private_key: "secret" }]],
    ["overstated production", [{
      ...contract[0], production_configuration_complete: true,
    }]],
    ["wrong schema", [{ ...contract[0], schema_version: "202609110001" }]],
  ])("fails closed for a malformed schema contract: %s", async (_label, malformed) => {
    loadSchemaContract.mockResolvedValue(malformed);
    const result = await evaluateHostedPreviewReadiness(
      hostedEnvironment, { loadSchemaContract }, revision,
    );
    expect(result.state).toBe("blocked");
    expect(result.checks.find((check) => check.code === "schema_contract"))
      .toEqual({
        code: "schema_contract",
        state: "blocked",
        detail: "Release schema and server-only connectivity could not be verified.",
      });
    expect(JSON.stringify(result)).not.toContain("SQLSTATE");
  });

  it("projects only coarse public health with no checks or configuration", async () => {
    const readiness = await evaluateHostedPreviewReadiness(
      hostedEnvironment, { loadSchemaContract }, revision,
    );
    expect(projectHostedPreviewHealth(readiness)).toEqual({
      status: "ready",
      release: HOSTED_PREVIEW_RELEASE_ID,
      environment: "hosted_preview",
      notificationDelivery: "in_app_only",
      productionReady: false,
    });
  });
});

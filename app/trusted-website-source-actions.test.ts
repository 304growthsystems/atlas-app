import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ createClient: vi.fn(), revalidatePath: vi.fn() }));
vi.mock("@/lib/supabase/server", () => ({ createClient: mocks.createClient }));
vi.mock("server-only", () => ({}));
vi.mock("next/cache", () => ({ revalidatePath: mocks.revalidatePath }));

import { configureTrustedWebsiteSource } from "./trusted-website-source-actions";

const operationId = "91000000-0000-4000-8000-000000000001";
const targets = [{ key: `tsp1_${"a".repeat(64)}`, organizationName: "Fictional Client", routingOwnerName: "Morgan" }];
const clients = [{ key: `tsp1_${"b".repeat(64)}`, organizationName: "Fictional Client", clientName: "Client record" }];
const sources = [{
  controlKey: `tsp1_${"c".repeat(64)}`,
  organizationName: "Fictional Client", clientName: null, label: "Contact",
  externalSystemReference: "atlas-sites-studio", externalSiteReference: "pilot-site",
  externalFormReference: "contact", acceptedSchemaVersion: "atlas.website-lead.v1",
  verificationKeyFingerprint: "sha256:0123456789abcdef", status: "active" as const,
  replayWindowSeconds: 300, maxBodyBytes: 16384, followUpDays: 1,
  routingOwnerName: "Morgan", routingOwnerEligible: true,
  lastAcceptedSubmissionAt: null, lastSafeFailureCategory: null,
  lastSafeFailureAt: null, version: 1,
}];
const publicKey = Buffer.alloc(32, 7).toString("base64");

function form(mode = "create") {
  const value = new FormData();
  value.set("mode", mode);
  value.set("sourceIndex", mode === "update" ? "0" : "");
  value.set("targetIndex", "0");
  value.set("clientIndex", "0");
  value.set("externalSystemReference", " atlas-sites-studio ");
  value.set("externalSiteReference", " pilot-site ");
  value.set("externalFormReference", " contact ");
  value.set("sourceLabel", " Pilot contact ");
  value.set("verificationPublicKey", publicKey);
  value.set("status", "active");
  value.set("replayWindowSeconds", "300");
  value.set("maxBodyBytes", "16384");
  value.set("followUpDays", "1");
  return value;
}

beforeEach(() => vi.clearAllMocks());

describe("trusted Website source action", () => {
  it("returns the generated source key only for first creation", async () => {
    const sourceKey = `wli1_${"d".repeat(64)}`;
    const rpc = vi.fn().mockResolvedValue({ data: [{
      source_key: sourceKey, source_label: "Pilot contact", source_status: "active",
      verification_key_fingerprint: "sha256:0123456789abcdef", source_version: 1,
      replayed: false,
    }], error: null });
    mocks.createClient.mockResolvedValue({ rpc });
    const result = await configureTrustedWebsiteSource(operationId, targets, clients, sources, {}, form());
    expect(result.sourceKey).toBe(sourceKey);
    expect(result.message).toContain("has not configured Sites Studio production delivery");
    expect(rpc).toHaveBeenCalledWith("configure_trusted_website_lead_source", expect.objectContaining({
      p_mode: "create", p_source_control_key: null, p_target_key: targets[0].key,
      p_client_key: clients[0].key, p_verification_public_key_base64: publicKey,
      p_operation_id: operationId,
    }));
  });

  it("does not re-expose the source key on exact replay", async () => {
    const rpc = vi.fn().mockResolvedValue({ data: [{
      source_key: null, source_label: "Pilot contact", source_status: "active",
      verification_key_fingerprint: "sha256:0123456789abcdef", source_version: 1,
      replayed: true,
    }], error: null });
    mocks.createClient.mockResolvedValue({ rpc });
    const result = await configureTrustedWebsiteSource(operationId, targets, clients, sources, {}, form());
    expect(result.sourceKey).toBeUndefined();
    expect(result.message).toContain("already completed");
  });

  it("uses the actor-bound source key and version for reconfiguration", async () => {
    const rpc = vi.fn().mockResolvedValue({ data: [{
      source_key: null, source_label: "Pilot contact", source_status: "active",
      verification_key_fingerprint: "sha256:fedcba9876543210", source_version: 2,
      replayed: false,
    }], error: null });
    mocks.createClient.mockResolvedValue({ rpc });
    await configureTrustedWebsiteSource(operationId, targets, clients, sources, {}, form("update"));
    expect(rpc).toHaveBeenCalledWith("configure_trusted_website_lead_source", expect.objectContaining({
      p_mode: "update", p_source_control_key: sources[0].controlKey, p_expected_version: 1,
    }));
  });

  it("rejects malformed public keys and policy before opening a database client", async () => {
    const value = form();
    value.set("verificationPublicKey", "private-key-shaped-input");
    value.set("replayWindowSeconds", "901");
    await expect(configureTrustedWebsiteSource(operationId, targets, clients, sources, {}, value))
      .resolves.toEqual({ message: "Review the trusted Website source configuration." });
    expect(mocks.createClient).not.toHaveBeenCalled();
  });

  it("redacts SQL, UUID, and key material from authoritative errors", async () => {
    const rpc = vi.fn().mockResolvedValue({ data: null, error: {
      code: "XX000", message: `private SQL ${operationId} ${publicKey}`,
    } });
    mocks.createClient.mockResolvedValue({ rpc });
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);
    const result = await configureTrustedWebsiteSource(operationId, targets, clients, sources, {}, form());
    expect(JSON.stringify(result)).not.toContain(operationId);
    expect(JSON.stringify(result)).not.toContain(publicKey);
    expect(result.message).toContain("could not be configured");
    consoleError.mockRestore();
  });
});

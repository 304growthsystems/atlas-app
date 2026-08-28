import { describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

import {
  TrustedWebsiteSourceQueryError,
  isCanonicalEd25519PublicKey,
  loadTrustedWebsiteSourceWorkspace,
  trustedWebsiteFailureLabel,
} from "./trusted-website-source-provisioning";

const controlKey = `tsp1_${"a".repeat(64)}`;
const targetKey = `tsp1_${"b".repeat(64)}`;
const clientKey = `tsp1_${"c".repeat(64)}`;

describe("trusted Website source projections", () => {
  it("maps exact opaque source-readiness contracts", async () => {
    const rpc = vi.fn()
      .mockResolvedValueOnce({ data: [{
        target_key: targetKey,
        organization_name: "Fictional Harbor Dental",
        routing_owner_name: "Morgan Operator",
      }], error: null })
      .mockResolvedValueOnce({ data: [{
        client_key: clientKey,
        organization_name: "Fictional Harbor Dental",
        client_name: "Harbor Dental",
      }], error: null })
      .mockResolvedValueOnce({ data: [{
        source_control_key: controlKey,
        organization_name: "Fictional Harbor Dental",
        client_name: "Harbor Dental",
        source_label: "Contact form",
        external_system_reference: "atlas-sites-studio",
        external_site_reference: "harbor-site",
        external_form_reference: "contact",
        accepted_schema_version: "atlas.website-lead.v1",
        verification_key_fingerprint: "sha256:0123456789abcdef",
        source_status: "active",
        replay_window_seconds: 300,
        max_body_bytes: 16384,
        follow_up_days: 1,
        routing_owner_name: "Morgan Operator",
        routing_owner_eligible: true,
        last_accepted_submission_at: "2026-08-28T12:00:00Z",
        last_safe_failure_category: "invalid_payload",
        last_safe_failure_at: "2026-08-28T12:01:00Z",
        source_version: 2,
      }], error: null });
    const workspace = await loadTrustedWebsiteSourceWorkspace({ rpc });
    expect(workspace).toMatchObject({
      targets: [{ key: targetKey, organizationName: "Fictional Harbor Dental" }],
      clients: [{ key: clientKey, clientName: "Harbor Dental" }],
      sources: [{
        controlKey,
        verificationKeyFingerprint: "sha256:0123456789abcdef",
        routingOwnerEligible: true,
        version: 2,
      }],
    });
    expect(JSON.stringify(workspace)).not.toMatch(/[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}/iu);
  });

  it("returns null when explicit platform authority is absent", async () => {
    const rpc = vi.fn()
      .mockResolvedValueOnce({ data: null, error: { message: "NOT_AUTHORIZED" } })
      .mockResolvedValue({ data: [], error: null });
    await expect(loadTrustedWebsiteSourceWorkspace({ rpc })).resolves.toBeNull();
  });

  it("fails closed on extra projection fields and raw identifiers", async () => {
    const rpc = vi.fn()
      .mockResolvedValueOnce({ data: [{
        target_key: targetKey,
        organization_name: "Safe",
        routing_owner_name: "Operator",
        organization_id: "90000000-0000-4000-8000-000000000001",
      }], error: null })
      .mockResolvedValue({ data: [], error: null });
    await expect(loadTrustedWebsiteSourceWorkspace({ rpc }))
      .rejects.toBeInstanceOf(TrustedWebsiteSourceQueryError);
  });

  it("accepts only canonical raw 32-byte Ed25519 public-key Base64", () => {
    expect(isCanonicalEd25519PublicKey(Buffer.alloc(32, 7).toString("base64"))).toBe(true);
    expect(isCanonicalEd25519PublicKey(Buffer.alloc(31, 7).toString("base64"))).toBe(false);
    expect(isCanonicalEd25519PublicKey(`${Buffer.alloc(32, 7).toString("base64")}\n`)).toBe(false);
  });

  it("uses coarse safe failure labels", () => {
    expect(trustedWebsiteFailureLabel("replay_conflict")).toBe("Changed submission replay rejected");
    expect(trustedWebsiteFailureLabel(null)).toBe("No verified-source failure recorded");
    expect(trustedWebsiteFailureLabel("private SQL detail")).toBe("Temporary intake failure");
  });
});

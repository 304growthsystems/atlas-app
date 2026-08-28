import { describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

import {
  InitialClientAccessQueryError,
  isInitialClientAccessSecret,
  loadInitialClientAccessPreview,
  loadInitialClientAccessWorkspace,
} from "./initial-client-access";

const clientKey = `mcp1_${"a".repeat(64)}`;
const invitationKey = `ica1_${"b".repeat(64)}`;
const secret = `aci1_${"c".repeat(64)}`;

describe("initial Client access projections", () => {
  it("maps only exact candidate and invitation contracts", async () => {
    const rpc = vi.fn()
      .mockResolvedValueOnce({ data: [{
        client_key: clientKey,
        organization_name: "Fictional Harbor Dental",
        prepared_owner_email: "OWNER@EXAMPLE.TEST",
        owner_invitation_status: "not_issued",
        administrator_invitation_status: "revoked",
      }], error: null })
      .mockResolvedValueOnce({ data: [{
        invitation_key: invitationKey,
        organization_name: "Fictional Harbor Dental",
        invited_role: "administrator",
        invited_email: "ADMIN@EXAMPLE.TEST",
        effective_status: "pending",
        expires_at: "2026-09-08T12:00:00.000Z",
        version: 1,
      }], error: null });
    await expect(loadInitialClientAccessWorkspace({ rpc })).resolves.toEqual({
      candidates: [{
        key: clientKey,
        organizationName: "Fictional Harbor Dental",
        preparedOwnerEmail: "owner@example.test",
        ownerStatus: "not_issued",
        administratorStatus: "revoked",
      }],
      invitations: [{
        key: invitationKey,
        organizationName: "Fictional Harbor Dental",
        invitedRole: "administrator",
        invitedEmail: "admin@example.test",
        status: "pending",
        expiresAt: "2026-09-08T12:00:00.000Z",
        version: 1,
      }],
    });
  });

  it("fails closed on extra fields and unsafe labels", async () => {
    const rpc = vi.fn()
      .mockResolvedValueOnce({ data: [{
        client_key: clientKey,
        organization_name: "Safe",
        prepared_owner_email: "owner@example.test",
        owner_invitation_status: "not_issued",
        administrator_invitation_status: "not_issued",
        organization_id: "00000000-0000-4000-8000-000000000001",
      }], error: null })
      .mockResolvedValueOnce({ data: [], error: null });
    await expect(loadInitialClientAccessWorkspace({ rpc }))
      .rejects.toBeInstanceOf(InitialClientAccessQueryError);
  });

  it("loads an authenticated safe preview without identifiers", async () => {
    const rpc = vi.fn().mockResolvedValue({ data: [{
      invitation_key: invitationKey,
      organization_name: "Fictional Client",
      invited_role: "owner",
      expires_at: "2026-09-08T12:00:00Z",
      version: 1,
    }], error: null });
    await expect(loadInitialClientAccessPreview({ rpc }, secret)).resolves.toEqual({
      key: invitationKey,
      organizationName: "Fictional Client",
      invitedRole: "owner",
      expiresAt: "2026-09-08T12:00:00Z",
      version: 1,
    });
    expect(rpc).toHaveBeenCalledWith("get_initial_client_access_invitation_preview", {
      p_acceptance_secret: secret,
    });
  });

  it("rejects malformed secrets before any RPC", async () => {
    const rpc = vi.fn();
    await expect(loadInitialClientAccessPreview({ rpc }, "not-a-secret")).resolves.toBeNull();
    expect(rpc).not.toHaveBeenCalled();
    expect(isInitialClientAccessSecret(secret)).toBe(true);
    expect(isInitialClientAccessSecret(secret.toUpperCase())).toBe(false);
  });
});

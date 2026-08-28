import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  createClient: vi.fn(),
  redirect: vi.fn(),
  revalidatePath: vi.fn(),
}));

vi.mock("@/lib/supabase/server", () => ({ createClient: mocks.createClient }));
vi.mock("server-only", () => ({}));
vi.mock("next/navigation", () => ({ redirect: mocks.redirect }));
vi.mock("next/cache", () => ({ revalidatePath: mocks.revalidatePath }));

import {
  acceptInitialClientAccessInvitation,
  issueInitialClientAccessInvitation,
  revokeInitialClientAccessInvitation,
} from "./initial-client-access-actions";

const operationId = "81000000-0000-4000-8000-000000000001";
const clientKey = `mcp1_${"a".repeat(64)}`;
const invitationKey = `ica1_${"b".repeat(64)}`;
const secret = `aci1_${"c".repeat(64)}`;
const candidates = [{
  key: clientKey,
  organizationName: "Fictional Pilot Client",
  preparedOwnerEmail: "owner@pilot.example",
  ownerStatus: "not_issued" as const,
  administratorStatus: "not_issued" as const,
}];

function issueForm(role = "owner", email = "") {
  const form = new FormData();
  form.set("candidateIndex", "0");
  form.set("invitedRole", role);
  form.set("administratorEmail", email);
  return form;
}

function acceptanceForm(
  acceptanceSecret = secret,
  key = invitationKey,
  expectedVersion = "1",
) {
  const form = new FormData();
  form.set("acceptanceSecret", acceptanceSecret);
  form.set("invitationKey", key);
  form.set("expectedVersion", expectedVersion);
  return form;
}

beforeEach(() => {
  vi.clearAllMocks();
  process.env.APP_URL = "http://127.0.0.1:3000/";
});

describe("initial Client invitation actions", () => {
  it("returns the opaque link only on first issuance and states that no email was sent", async () => {
    const rpc = vi.fn().mockResolvedValue({ data: [{
      invitation_key: invitationKey,
      organization_name: "Fictional Pilot Client",
      invited_role: "owner",
      expires_at: "2026-09-08T12:00:00Z",
      acceptance_path: `/invitations/${secret}`,
      replayed: false,
    }], error: null });
    mocks.createClient.mockResolvedValue({ rpc });
    const result = await issueInitialClientAccessInvitation(operationId, candidates, {}, issueForm());
    expect(result.invitationUrl).toBe(`http://127.0.0.1:3000/invitations/${secret}`);
    expect(result.message).toContain("has not sent an email");
    expect(rpc).toHaveBeenCalledWith("issue_initial_client_access_invitation", {
      p_client_key: clientKey,
      p_invited_role: "owner",
      p_invited_email: "owner@pilot.example",
      p_expires_in_hours: 168,
      p_operation_id: operationId,
    });
  });

  it("never re-exposes a link on exact issuance replay", async () => {
    const rpc = vi.fn().mockResolvedValue({ data: [{
      invitation_key: invitationKey,
      organization_name: "Fictional Pilot Client",
      invited_role: "owner",
      expires_at: "2026-09-08T12:00:00Z",
      acceptance_path: null,
      replayed: true,
    }], error: null });
    mocks.createClient.mockResolvedValue({ rpc });
    const result = await issueInitialClientAccessInvitation(operationId, candidates, {}, issueForm());
    expect(result.success).toBe(true);
    expect(result.invitationUrl).toBeUndefined();
    expect(result.message).toContain("no longer available");
    expect(JSON.stringify(result)).not.toContain("aci1_");
  });

  it("uses an explicit Administrator email and rejects malformed selection before RPC", async () => {
    const rpc = vi.fn().mockResolvedValue({ data: [], error: null });
    mocks.createClient.mockResolvedValue({ rpc });
    await issueInitialClientAccessInvitation(operationId, candidates, {}, issueForm("administrator", " ADMIN@EXAMPLE.TEST "));
    expect(rpc).toHaveBeenCalledWith("issue_initial_client_access_invitation", expect.objectContaining({
      p_invited_role: "administrator", p_invited_email: "admin@example.test",
    }));
    vi.clearAllMocks();
    await expect(issueInitialClientAccessInvitation(operationId, candidates, {}, issueForm("salesperson")))
      .resolves.toEqual({ message: "Review the initial Client invitation details." });
    expect(mocks.createClient).not.toHaveBeenCalled();
  });

  it("redacts authoritative issuance failures and malformed success", async () => {
    const rpc = vi.fn()
      .mockResolvedValueOnce({ data: null, error: { code: "XX000", message: "private SQL secret hash" } })
      .mockResolvedValueOnce({ data: [{ acceptance_path: `/invitations/${secret}` }], error: null });
    mocks.createClient.mockResolvedValue({ rpc });
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);
    const failed = await issueInitialClientAccessInvitation(operationId, candidates, {}, issueForm());
    const malformed = await issueInitialClientAccessInvitation(operationId, candidates, {}, issueForm());
    expect(JSON.stringify([failed, malformed])).not.toMatch(/private SQL|secret hash|aci1_/u);
    expect(failed.message).toContain("could not be completed");
    expect(malformed.message).toContain("could not be completed");
    consoleError.mockRestore();
  });

  it("accepts through the opaque contract and enters Client Home", async () => {
    const rpc = vi.fn().mockResolvedValue({ data: [{
      organization_name: "Fictional Pilot Client",
      accepted_role: "owner",
      start_path: "/client-home",
      replayed: false,
    }], error: null });
    mocks.createClient.mockResolvedValue({ rpc });
    await acceptInitialClientAccessInvitation(operationId, {}, acceptanceForm());
    expect(rpc).toHaveBeenCalledWith("accept_initial_client_access_invitation", {
      p_acceptance_secret: secret,
      p_invitation_key: invitationKey,
      p_expected_version: 1,
      p_operation_id: operationId,
    });
    expect(mocks.redirect).toHaveBeenCalledWith("/client-home");
  });

  it("safely contains unavailable acceptance and supports revocation", async () => {
    const rpc = vi.fn()
      .mockResolvedValueOnce({ data: null, error: { code: "42501", message: "CLIENT_ACCESS_INVITATION_UNAVAILABLE private uuid" } })
      .mockResolvedValueOnce({ data: [{ status: "revoked", replayed: false }], error: null });
    mocks.createClient.mockResolvedValue({ rpc });
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);
    const failed = await acceptInitialClientAccessInvitation(operationId, {}, acceptanceForm());
    expect(failed?.message).toContain("expired, revoked, used, or intended for another account");
    expect(JSON.stringify(failed)).not.toContain("private uuid");
    const revoked = await revokeInitialClientAccessInvitation(operationId, invitationKey, 1, {}, new FormData());
    expect(revoked).toEqual({ success: true, message: "The invitation is revoked and can no longer be accepted." });
    consoleError.mockRestore();
  });

  it("keeps the reusable secret out of bound Server Action arguments", () => {
    expect(acceptInitialClientAccessInvitation.length).toBe(3);
  });
});

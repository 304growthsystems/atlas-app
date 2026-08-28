import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  createClient: vi.fn(),
  loadPreview: vi.fn(),
}));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/supabase/server", () => ({ createClient: mocks.createClient }));
vi.mock("@/lib/initial-client-access", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@/lib/initial-client-access")>();
  return { ...actual, loadInitialClientAccessPreview: mocks.loadPreview };
});
vi.mock("@/components/initial-client-access-accept-form", () => ({
  InitialClientAccessAcceptForm: ({ preview }: { preview: { organizationName: string; invitedRole: string } }) => (
    <div>Accept {preview.invitedRole} for {preview.organizationName}</div>
  ),
}));

import InitialClientAccessInvitationPage from "./page";

const secret = `aci1_${"c".repeat(64)}`;

describe("initial Client invitation page", () => {
  beforeEach(() => vi.clearAllMocks());

  it("reveals no Client context before authentication", async () => {
    mocks.createClient.mockResolvedValue({ auth: { getUser: vi.fn().mockResolvedValue({ data: { user: null } }) } });
    const html = renderToStaticMarkup(await InitialClientAccessInvitationPage({ params: Promise.resolve({ acceptanceSecret: secret }) }));
    expect(html).toContain("Sign in to review your invitation");
    expect(html).not.toContain("Fictional Client");
    expect(mocks.loadPreview).not.toHaveBeenCalled();
  });

  it("shows only safe Organization and fixed role after identity-bound preview", async () => {
    mocks.createClient.mockResolvedValue({ auth: { getUser: vi.fn().mockResolvedValue({ data: { user: { id: "private" } } }) } });
    mocks.loadPreview.mockResolvedValue({
      key: `ica1_${"b".repeat(64)}`,
      organizationName: "Fictional Client",
      invitedRole: "owner",
      expiresAt: "2026-09-08T12:00:00Z",
      version: 1,
    });
    const html = renderToStaticMarkup(await InitialClientAccessInvitationPage({ params: Promise.resolve({ acceptanceSecret: secret }) }));
    expect(html).toContain("Join Fictional Client");
    expect(html).toContain("Accept owner for Fictional Client");
    expect(html).not.toMatch(/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/iu);
  });

  it("uses one coarse unavailable state for invalid or inaccessible invitations", async () => {
    mocks.createClient.mockResolvedValue({ auth: { getUser: vi.fn().mockResolvedValue({ data: { user: { id: "private" } } }) } });
    mocks.loadPreview.mockResolvedValue(null);
    const html = renderToStaticMarkup(await InitialClientAccessInvitationPage({ params: Promise.resolve({ acceptanceSecret: secret }) }));
    expect(html).toContain("Invitation unavailable");
    expect(html).toContain("expired, revoked, already used, or intended for another account");
  });
});

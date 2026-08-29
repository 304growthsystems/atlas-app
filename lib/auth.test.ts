import { beforeEach, describe, expect, it, vi } from "vitest";
import { AuthSessionMissingError } from "@supabase/supabase-js";

const mocks = vi.hoisted(() => ({
  createClient: vi.fn(),
  redirect: vi.fn(),
}));

vi.mock("server-only", () => ({}));
vi.mock("react", () => ({ cache: <T extends (...args: never[]) => unknown>(fn: T) => fn }));
vi.mock("@/lib/supabase/server", () => ({ createClient: mocks.createClient }));
vi.mock("next/navigation", () => ({ redirect: mocks.redirect }));

import { getCurrentContext } from "./auth";

const user = { id: "10000000-0000-4000-8000-000000000001" };
const activeOrganizationId = "20000000-0000-4000-8000-000000000001";
const activeMembership = {
  id: "30000000-0000-4000-8000-000000000001",
  organization_id: activeOrganizationId,
  role: "owner",
  status: "active",
  organizations: { id: activeOrganizationId, name: "Atlas", status: "active" },
};
const activeContextRow = {
  membership_id: activeMembership.id,
  organization_id: activeOrganizationId,
  organization_name: "Atlas",
  membership_role: "owner",
  membership_status: "active",
};

function arrangeContext({
  profile,
  current = [activeContextRow],
  choices = [],
  authResult = { data: { user }, error: null },
}: {
  profile: { active_organization_id: string | null; status: string } | null;
  current?: unknown[];
  choices?: unknown[];
  authResult?: { data: { user: typeof user | null }; error: Error | null };
}) {
  const profileQuery = {
    select: vi.fn(() => profileQuery),
    eq: vi.fn(() => profileQuery),
    maybeSingle: vi.fn().mockResolvedValue({ data: profile, error: null }),
  };
  const rpc = vi.fn((name: string) => Promise.resolve({
    data: name === "get_current_membership_context" ? current : choices,
    error: null,
  }));
  const supabase = {
    auth: { getUser: vi.fn().mockResolvedValue(authResult) },
    from: vi.fn(() => profileQuery),
    rpc,
  };
  mocks.createClient.mockResolvedValue(supabase);
  return { supabase, profileQuery, rpc };
}

describe("getCurrentContext", () => {
  beforeEach(() => vi.clearAllMocks());

  it("routes a missing Auth session to login without reading application data", async () => {
    const redirectError = new Error("NEXT_REDIRECT");
    mocks.redirect.mockImplementation(() => { throw redirectError; });
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);
    const { supabase, rpc } = arrangeContext({
      profile: null,
      authResult: {
        data: { user: null },
        error: new AuthSessionMissingError(),
      },
    });

    await expect(getCurrentContext()).rejects.toBe(redirectError);

    expect(mocks.redirect).toHaveBeenCalledWith("/login");
    expect(supabase.from).not.toHaveBeenCalled();
    expect(rpc).not.toHaveBeenCalled();
    expect(consoleError).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it("fails closed and redacts genuine Auth provider errors", async () => {
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);
    const providerError = Object.assign(new Error("sensitive provider detail"), {
      code: "provider_unavailable",
    });
    const { supabase, rpc } = arrangeContext({
      profile: null,
      authResult: { data: { user: null }, error: providerError },
    });

    await expect(getCurrentContext()).rejects.toThrow("AUTH_CONTEXT_FAILED");

    expect(mocks.redirect).not.toHaveBeenCalled();
    expect(supabase.from).not.toHaveBeenCalled();
    expect(rpc).not.toHaveBeenCalled();
    expect(consoleError).toHaveBeenCalledWith("Current user lookup failed", {
      code: "provider_unavailable",
    });
    expect(consoleError).not.toHaveBeenCalledWith(
      expect.stringContaining("sensitive provider detail"),
    );
    consoleError.mockRestore();
  });

  it("routes an authenticated Auth-only user into first-run onboarding", async () => {
    const redirectError = new Error("NEXT_REDIRECT");
    mocks.redirect.mockImplementation(() => { throw redirectError; });
    const { supabase, rpc } = arrangeContext({ profile: null });

    await expect(getCurrentContext()).rejects.toBe(redirectError);

    expect(mocks.redirect).toHaveBeenCalledWith("/onboarding");
    expect(supabase.from).toHaveBeenCalledTimes(1);
    expect(rpc).not.toHaveBeenCalled();
  });

  it("rejects an inactive profile before using otherwise active organization or membership context", async () => {
    const redirectError = new Error("NEXT_REDIRECT");
    mocks.redirect.mockImplementation(() => { throw redirectError; });
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);
    const { supabase, rpc } = arrangeContext({
      profile: { active_organization_id: activeOrganizationId, status: "archived" },
    });

    await expect(getCurrentContext()).rejects.toBe(redirectError);

    expect(mocks.redirect).toHaveBeenCalledWith("/login?error=workspace_access");
    expect(supabase.from).toHaveBeenCalledTimes(1);
    expect(supabase.from).toHaveBeenCalledWith("profiles");
    expect(rpc).not.toHaveBeenCalled();
    expect(consoleError).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it("returns the established context shape for an active profile with active organization and membership", async () => {
    const { supabase } = arrangeContext({
      profile: { active_organization_id: activeOrganizationId, status: "active" },
    });

    await expect(getCurrentContext()).resolves.toEqual({
      supabase,
      user,
      membership: activeMembership,
      organizationId: activeOrganizationId,
    });

    expect(mocks.redirect).not.toHaveBeenCalled();
    expect(supabase.rpc).toHaveBeenCalledWith("get_current_membership_context");
    expect(supabase.from).not.toHaveBeenCalledWith("organization_memberships");
  });

  it("routes a stale selection through opaque self choices without reading Membership rows", async () => {
    const redirectError = new Error("NEXT_REDIRECT");
    mocks.redirect.mockImplementation(() => { throw redirectError; });
    const { supabase, rpc } = arrangeContext({
      profile: { active_organization_id: activeOrganizationId, status: "active" },
      current: [],
      choices: [{
        organization_key: `org1_${"a".repeat(64)}`,
        organization_name: "Recovery Organization",
        membership_role: "administrator",
      }],
    });

    await expect(getCurrentContext()).rejects.toBe(redirectError);
    expect(mocks.redirect).toHaveBeenCalledWith("/organizations/select");
    expect(rpc).toHaveBeenCalledWith("get_my_organization_choices");
    expect(supabase.from).not.toHaveBeenCalledWith("organization_memberships");
  });
});

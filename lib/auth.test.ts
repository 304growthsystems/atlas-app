import { beforeEach, describe, expect, it, vi } from "vitest";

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
  organizations: { id: activeOrganizationId, name: "Atlas", status: "active" },
};

function arrangeContext({ profile }: { profile: { active_organization_id: string | null; status: string } | null }) {
  const profileQuery = {
    select: vi.fn(() => profileQuery),
    eq: vi.fn(() => profileQuery),
    maybeSingle: vi.fn().mockResolvedValue({ data: profile, error: null }),
  };
  const membershipQuery = {
    data: [activeMembership],
    error: null,
    select: vi.fn(() => membershipQuery),
    eq: vi.fn(() => membershipQuery),
  };
  const supabase = {
    auth: { getUser: vi.fn().mockResolvedValue({ data: { user }, error: null }) },
    from: vi.fn((table: string) => table === "profiles" ? profileQuery : membershipQuery),
  };
  mocks.createClient.mockResolvedValue(supabase);
  return { supabase, profileQuery, membershipQuery };
}

describe("getCurrentContext", () => {
  beforeEach(() => vi.clearAllMocks());

  it("routes an authenticated Auth-only user into first-run onboarding", async () => {
    const redirectError = new Error("NEXT_REDIRECT");
    mocks.redirect.mockImplementation(() => { throw redirectError; });
    const { supabase, membershipQuery } = arrangeContext({ profile: null });

    await expect(getCurrentContext()).rejects.toBe(redirectError);

    expect(mocks.redirect).toHaveBeenCalledWith("/onboarding");
    expect(supabase.from).toHaveBeenCalledTimes(1);
    expect(membershipQuery.select).not.toHaveBeenCalled();
  });

  it("rejects an inactive profile before using otherwise active organization or membership context", async () => {
    const redirectError = new Error("NEXT_REDIRECT");
    mocks.redirect.mockImplementation(() => { throw redirectError; });
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);
    const { supabase, membershipQuery } = arrangeContext({
      profile: { active_organization_id: activeOrganizationId, status: "archived" },
    });

    await expect(getCurrentContext()).rejects.toBe(redirectError);

    expect(mocks.redirect).toHaveBeenCalledWith("/login?error=workspace_access");
    expect(supabase.from).toHaveBeenCalledTimes(1);
    expect(supabase.from).toHaveBeenCalledWith("profiles");
    expect(membershipQuery.select).not.toHaveBeenCalled();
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
  });
});

import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  createClient: vi.fn(),
  loadOrganizationChoices: vi.fn(),
  redirect: vi.fn((path: string) => { throw new Error(`NEXT_REDIRECT:${path}`); }),
}));

vi.mock("server-only", () => ({}));
vi.mock("@/lib/supabase/server", () => ({ createClient: mocks.createClient }));
vi.mock("@/lib/membership-context", () => ({
  loadOrganizationChoices: mocks.loadOrganizationChoices,
}));
vi.mock("@/app/actions", () => ({ setActiveOrganization: vi.fn() }));
vi.mock("@/components/forms/action-form", () => ({
  ActionForm: ({ children }: { children: React.ReactNode }) => <form>{children}<button>Continue</button></form>,
}));
vi.mock("next/navigation", () => ({ redirect: mocks.redirect }));

import SelectOrganization from "./page";

const organizationKey = `org1_${"a".repeat(64)}`;
const organizationId = "20000000-0000-4000-8000-000000000001";

beforeEach(() => {
  vi.clearAllMocks();
  mocks.createClient.mockResolvedValue({
    auth: { getUser: vi.fn().mockResolvedValue({ data: { user: { id: "self" } } }) },
  });
  mocks.loadOrganizationChoices.mockResolvedValue([{
    organizationKey,
    organizationName: "Atlas Alpha",
    role: "owner",
  }]);
});

describe("Organization selector", () => {
  it("renders only opaque internal Organization choices", async () => {
    mocks.loadOrganizationChoices.mockResolvedValue([
      { organizationKey, organizationName: "Atlas Alpha", role: "owner" },
      { organizationKey: `org1_${"b".repeat(64)}`, organizationName: "Portal Only", role: "advertiser" },
    ]);
    const html = renderToStaticMarkup(await SelectOrganization());
    expect(html).toContain(`name="organizationKey"`);
    expect(html).toContain(`value="${organizationKey}"`);
    expect(html).toContain("Atlas Alpha");
    expect(html).not.toContain("Portal Only");
    expect(html).not.toContain(organizationId);
    expect(html).not.toMatch(/organizationId|membershipId|userId/);
  });

  it("routes external-only access safely without rendering its Organization", async () => {
    mocks.loadOrganizationChoices.mockResolvedValue([{
      organizationKey,
      organizationName: "Portal Only",
      role: "advertiser",
    }]);
    await expect(SelectOrganization())
      .rejects.toThrow("NEXT_REDIRECT:/login?error=workspace_access");
  });

  it("routes an Auth-only user into onboarding", async () => {
    mocks.loadOrganizationChoices.mockResolvedValue([]);
    await expect(SelectOrganization()).rejects.toThrow("NEXT_REDIRECT:/onboarding");
  });
});

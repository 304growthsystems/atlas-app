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
vi.mock("@/components/organizations/organization-onboarding-form", () => ({
  OrganizationOnboardingForm: () => <form>Organization setup form</form>,
}));
vi.mock("next/navigation", () => ({ redirect: mocks.redirect }));

import Onboarding from "./page";

beforeEach(() => {
  vi.clearAllMocks();
  mocks.createClient.mockResolvedValue({
    auth: { getUser: vi.fn().mockResolvedValue({ data: { user: { id: "self" } } }) },
  });
  mocks.loadOrganizationChoices.mockResolvedValue([]);
});

describe("Organization onboarding gate", () => {
  it("shows first-run setup only when the self-choice projection is empty", async () => {
    const html = renderToStaticMarkup(await Onboarding());
    expect(html).toContain("Create your organization");
    expect(html).toContain("Organization setup form");
  });

  it("routes every existing active Membership to selection without reading raw IDs", async () => {
    mocks.loadOrganizationChoices.mockResolvedValue([{
      organizationKey: `org1_${"a".repeat(64)}`,
      organizationName: "Existing Organization",
      role: "advertiser",
    }]);
    await expect(Onboarding()).rejects.toThrow("NEXT_REDIRECT:/organizations/select");
  });

  it("requires authentication before resolving Membership choices", async () => {
    mocks.createClient.mockResolvedValue({
      auth: { getUser: vi.fn().mockResolvedValue({ data: { user: null } }) },
    });
    await expect(Onboarding()).rejects.toThrow("NEXT_REDIRECT:/login");
    expect(mocks.loadOrganizationChoices).not.toHaveBeenCalled();
  });
});

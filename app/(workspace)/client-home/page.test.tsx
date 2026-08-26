import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));
const mocks = vi.hoisted(() => ({
  getCurrentContext: vi.fn(), loadClientHome: vi.fn(), clientHomeEvaluation: vi.fn(),
  loadCurrentManagedServiceContext: vi.fn(),
  notFound: vi.fn(() => { throw new Error("NEXT_NOT_FOUND"); }),
}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));
vi.mock("@/lib/client-home", () => ({
  loadClientHome: mocks.loadClientHome, clientHomeEvaluation: mocks.clientHomeEvaluation,
}));
vi.mock("@/lib/managed-service", () => ({
  loadCurrentManagedServiceContext: mocks.loadCurrentManagedServiceContext,
}));
vi.mock("next/navigation", () => ({ notFound: mocks.notFound }));

import ClientHomePage from "./page";

beforeEach(() => {
  vi.clearAllMocks();
  mocks.getCurrentContext.mockResolvedValue({ membership: {
    role: "owner", organizations: { name: "Acme Dental" },
  }, supabase: {} });
  mocks.loadCurrentManagedServiceContext.mockResolvedValue(null);
  mocks.loadClientHome.mockResolvedValue([]);
  mocks.clientHomeEvaluation.mockReturnValue({
    organizationTimezone: "America/New_York", evaluatedSourceCount: 0,
    isTruncated: false, evaluationComplete: true,
    salesState: "non_applicable", onboardingState: "non_applicable",
    requestState: "complete", deliveryState: "non_applicable",
    reportState: "non_applicable",
  });
});

describe("Client Home page", () => {
  it.each(["owner", "administrator"])("renders direct %s access", async (role) => {
    mocks.getCurrentContext.mockResolvedValue({ membership: {
      role, organizations: { name: "Acme Dental" },
    }, supabase: {} });
    const html = renderToStaticMarkup(await ClientHomePage());
    expect(html).toContain("Welcome to Acme Dental");
    expect(html).toContain("Needs your attention");
    expect(mocks.loadClientHome).toHaveBeenCalledWith(40);
  });

  it.each(["sales_manager", "salesperson", "finance", "designer", "advertiser"])(
    "denies direct %s before Home reads",
    async (role) => {
      mocks.getCurrentContext.mockResolvedValue({ membership: {
        role, organizations: { name: "Acme Dental" },
      }, supabase: {} });
      await expect(ClientHomePage()).rejects.toThrow("NEXT_NOT_FOUND");
      expect(mocks.loadCurrentManagedServiceContext).not.toHaveBeenCalled();
      expect(mocks.loadClientHome).not.toHaveBeenCalled();
    },
  );

  it("denies active managed context before Home reads", async () => {
    mocks.loadCurrentManagedServiceContext.mockResolvedValue({
      providerName: "Provider", clientName: "Acme Dental", effectiveRole: "administrator",
      scopes: ["client_core"],
    });
    await expect(ClientHomePage()).rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.loadClientHome).not.toHaveBeenCalled();
  });
});

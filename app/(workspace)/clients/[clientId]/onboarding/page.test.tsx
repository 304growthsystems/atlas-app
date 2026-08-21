import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

const mocks = vi.hoisted(() => ({
  getCurrentContext: vi.fn(), loadClient: vi.fn(), loadSummary: vi.fn(),
  loadServices: vi.fn(), loadOwnerOptions: vi.fn(), loadCatalog: vi.fn(),
  loadObligations: vi.fn(), guided: vi.fn(),
  loadWorkspaceModuleAccess: vi.fn(),
  notFound: vi.fn(() => { throw new Error("NEXT_NOT_FOUND"); }),
}));

vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));
vi.mock("@/lib/client-access", () => ({ loadClient: mocks.loadClient }));
vi.mock("@/lib/client-360", () => ({ loadClient360Summary: mocks.loadSummary }));
vi.mock("@/lib/client-services", () => ({
  loadClientServices: mocks.loadServices,
  loadClientServiceOwnerOptions: mocks.loadOwnerOptions,
}));
vi.mock("@/lib/module-entitlements", () => ({
  loadWorkspaceModuleAccess: mocks.loadWorkspaceModuleAccess,
}));
vi.mock("@/lib/service-definitions", () => ({ loadServiceCatalog: mocks.loadCatalog }));
vi.mock("@/lib/service-obligations", () => ({ loadServiceObligations: mocks.loadObligations }));
vi.mock("@/components/clients/guided-service-onboarding", () => ({
  GuidedServiceOnboarding: (props: unknown) => {
    mocks.guided(props);
    return <div>Guided workspace</div>;
  },
}));
vi.mock("next/navigation", () => ({ notFound: mocks.notFound }));

import ClientServiceOnboardingPage from "./page";

const clientId = "60000000-0000-4000-8000-000000000001";
const serviceId = "61000000-0000-4000-8000-000000000001";
const service = { clientServiceId: serviceId };
const summary = {
  projection: "operational",
  serviceDeliveryEnabled: true,
  hasPrimaryContact: false,
  hasPrimaryLocation: false,
  currentServiceCount: 1,
  activeServiceCount: 0,
  activeObligationCount: 0,
  openOccurrenceCount: 0,
};

async function renderPage(id = clientId) {
  return renderToStaticMarkup(await ClientServiceOnboardingPage({
    params: Promise.resolve({ clientId: id }),
  }));
}

beforeEach(() => {
  vi.clearAllMocks();
  mocks.getCurrentContext.mockResolvedValue({ membership: { role: "owner" } });
  mocks.loadWorkspaceModuleAccess.mockResolvedValue({
    clientOperations: true,
    directMail: false,
  });
  mocks.loadClient.mockResolvedValue({ clientId, name: "Fictional Client" });
  mocks.loadSummary.mockResolvedValue(summary);
  mocks.loadServices.mockResolvedValue([service]);
  mocks.loadCatalog.mockResolvedValue([]);
  mocks.loadOwnerOptions.mockResolvedValue([]);
  mocks.loadObligations.mockResolvedValue([]);
});

describe("Client Service onboarding page", () => {
  it("composes exact authoritative reads into one guided workspace", async () => {
    const html = await renderPage();
    expect(mocks.loadClient).toHaveBeenCalledWith(clientId);
    expect(mocks.loadSummary).toHaveBeenCalledWith(clientId);
    expect(mocks.loadServices).toHaveBeenCalledWith(clientId, "current");
    expect(mocks.loadCatalog).toHaveBeenCalledWith("active");
    expect(mocks.loadOwnerOptions).toHaveBeenCalledOnce();
    expect(mocks.loadObligations).toHaveBeenCalledWith(serviceId, "current");
    expect(mocks.guided).toHaveBeenCalledWith(expect.objectContaining({
      clientId, summary, canManageOccurrences: true,
      services: [{ service, obligations: [] }],
    }));
    expect(html).toContain("Fictional Client onboarding");
    expect(html).toContain("Return to Client 360");
    expect(html).toContain("Guided workspace");
  });

  it("keeps Sales Manager access but withholds owner options and occurrence materialization", async () => {
    mocks.getCurrentContext.mockResolvedValue({ membership: { role: "sales_manager" } });
    await renderPage();
    expect(mocks.loadOwnerOptions).not.toHaveBeenCalled();
    expect(mocks.guided).toHaveBeenCalledWith(expect.objectContaining({
      ownerOptions: [], canManageOccurrences: false,
    }));
  });

  it("fails closed for malformed IDs and non-management roles", async () => {
    await expect(renderPage("not-a-uuid")).rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.loadClient).not.toHaveBeenCalled();

    vi.clearAllMocks();
    mocks.getCurrentContext.mockResolvedValue({ membership: { role: "salesperson" } });
    await expect(renderPage()).rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.loadClient).not.toHaveBeenCalled();
  });

  it("fails closed before Service reads when Service Delivery is disabled", async () => {
    mocks.loadWorkspaceModuleAccess.mockResolvedValue({
      clientOperations: false,
      directMail: true,
    });
    await expect(renderPage()).rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.loadClient).not.toHaveBeenCalled();
    expect(mocks.loadServices).not.toHaveBeenCalled();
  });

  it("coarsens missing Clients and non-operational projections", async () => {
    mocks.loadClient.mockResolvedValue(null);
    await expect(renderPage()).rejects.toThrow("NEXT_NOT_FOUND");

    mocks.loadClient.mockResolvedValue({ clientId, name: "Fictional Client" });
    mocks.loadSummary.mockResolvedValue({ ...summary, projection: "commercial" });
    await expect(renderPage()).rejects.toThrow("NEXT_NOT_FOUND");
  });
});

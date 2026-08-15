import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

const mocks = vi.hoisted(() => ({
  getCurrentContext: vi.fn(),
  loadClient: vi.fn(),
  loadClientService: vi.fn(),
  loadClientServiceOwnerOptions: vi.fn(),
  loadServiceObligations: vi.fn(),
  notFound: vi.fn(() => { throw new Error("NEXT_NOT_FOUND"); }),
}));

vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));
vi.mock("@/lib/client-access", () => ({ loadClient: mocks.loadClient }));
vi.mock("@/lib/client-services", () => ({
  loadClientService: mocks.loadClientService,
  loadClientServiceOwnerOptions: mocks.loadClientServiceOwnerOptions,
}));
vi.mock("@/lib/service-obligations", () => ({
  loadServiceObligations: mocks.loadServiceObligations,
}));
vi.mock("next/navigation", () => ({ notFound: mocks.notFound }));
vi.mock("@/components/clients/administration-controls", () => ({
  ClientServiceControls: ({ service }: { service: { canAssignOwner: boolean } }) => service.canAssignOwner
    ? <div>Service administration</div> : null,
}));
vi.mock("@/components/clients/service-obligation-controls", () => ({
  CreateServiceObligationControl: ({ clientServiceId: id }: { clientServiceId: string }) => (
    <button data-client-service-id={id}>New Obligation</button>
  ),
}));

import ClientServiceDetailPage from "./page";

const clientId = "40000000-0000-4000-8000-000000000001";
const serviceId = "43000000-0000-4000-8000-000000000001";
const obligationId = "45000000-0000-4000-8000-000000000001";

const client = { clientId, name: "Smith Plumbing" };
const service = {
  clientServiceId: serviceId,
  serviceDefinitionId: "44000000-0000-4000-8000-000000000001",
  serviceCode: "website_care",
  serviceName: "Website Care",
  status: "active",
  startedOn: "2028-01-01",
  endedOn: null,
  primaryOwnerDisplayName: "Olivia Owner",
  hasPrimaryOwner: true,
  primaryOwnerInactive: false,
  createdAt: "2028-01-01T00:00:00.000Z",
  updatedAt: "2028-01-01T00:00:00.000Z",
  canAssignOwner: true,
  canActivate: false,
  canPause: true,
  canResume: false,
  canEnd: true,
};
const obligation = {
  serviceObligationId: obligationId,
  code: "monthly_review",
  title: "Monthly Site Review",
  description: "Review the public site.",
  status: "active",
  scheduleType: "monthly",
  anchorOn: "2028-01-31",
  nextDueOn: "2028-02-29",
  createdAt: "2028-01-01T00:00:00.000Z",
  updatedAt: "2028-01-01T00:00:00.000Z",
  canEdit: true,
  canActivate: false,
  canRetire: true,
};

async function renderPage(options: {
  clientId?: string;
  serviceId?: string;
  obligations?: string;
} = {}) {
  return renderToStaticMarkup(await ClientServiceDetailPage({
    params: Promise.resolve({
      clientId: options.clientId ?? clientId,
      clientServiceId: options.serviceId ?? serviceId,
    }),
    searchParams: Promise.resolve({ obligations: options.obligations }),
  }));
}

beforeEach(() => {
  vi.clearAllMocks();
  mocks.getCurrentContext.mockResolvedValue({ membership: { role: "owner" } });
  mocks.loadClient.mockResolvedValue(client);
  mocks.loadClientService.mockResolvedValue(service);
  mocks.loadServiceObligations.mockResolvedValue([obligation]);
  mocks.loadClientServiceOwnerOptions.mockResolvedValue([]);
});

describe("Client Service detail workspace", () => {
  it("performs the exact three authorized reads with no Occurrence preload", async () => {
    const html = await renderPage();
    expect(mocks.loadClient).toHaveBeenCalledOnce();
    expect(mocks.loadClient).toHaveBeenCalledWith(clientId);
    expect(mocks.loadClientService).toHaveBeenCalledOnce();
    expect(mocks.loadClientService).toHaveBeenCalledWith(clientId, serviceId);
    expect(mocks.loadServiceObligations).toHaveBeenCalledOnce();
    expect(mocks.loadServiceObligations).toHaveBeenCalledWith(serviceId, "current");
    expect(mocks.loadClientServiceOwnerOptions).toHaveBeenCalledOnce();
    expect(html).toContain("Service administration");
    for (const value of [
      "Smith Plumbing", "Website Care", "Olivia Owner", "Obligations",
      "Monthly Site Review", "Monthly", "Anchor date", "Next due date",
    ]) expect(html).toContain(value);
    expect(html).not.toContain("Occurrences");
  });

  it("loads the retired Obligation scope exactly once", async () => {
    await renderPage({ obligations: "retired" });
    expect(mocks.loadServiceObligations).toHaveBeenCalledWith(serviceId, "retired");
    expect(mocks.loadServiceObligations).toHaveBeenCalledOnce();
  });

  it("renders authoritative inactive-owner warning", async () => {
    mocks.loadClientService.mockResolvedValue({
      ...service,
      primaryOwnerInactive: true,
      canPause: false,
    });
    const html = await renderPage();
    expect(html).toContain("The primary service owner is inactive.");
  });

  it("uses a safe Obligation empty state", async () => {
    mocks.loadServiceObligations.mockResolvedValue([]);
    const html = await renderPage();
    expect(html).toContain("No Service Obligations are visible in this view.");
    expect(html).not.toContain("No work");
  });

  it.each(["draft", "active", "paused"])(
    "offers Obligation creation under a %s Client Service",
    async (status) => {
      mocks.loadClientService.mockResolvedValue({ ...service, status });
      const html = await renderPage();
      expect(html).toContain("New Obligation");
      expect(html).toContain(`data-client-service-id=\"${serviceId}\"`);
    },
  );

  it("blocks Obligation creation under an ended Client Service", async () => {
    mocks.loadClientService.mockResolvedValue({
      ...service,
      status: "ended",
      canAssignOwner: false,
      canPause: false,
      canEnd: false,
    });
    const html = await renderPage();
    expect(html).not.toContain("New Obligation");
    expect(html).toContain("Ended Client Services cannot accept new Obligations.");
  });

  it("gives Finance a two-read Service detail with no inaccessible operations section", async () => {
    mocks.getCurrentContext.mockResolvedValue({ membership: { role: "finance" } });
    const html = await renderPage();
    expect(mocks.loadClient).toHaveBeenCalledOnce();
    expect(mocks.loadClientService).toHaveBeenCalledOnce();
    expect(mocks.loadServiceObligations).not.toHaveBeenCalled();
    expect(mocks.loadClientServiceOwnerOptions).not.toHaveBeenCalled();
    expect(html).toContain("Website Care");
    expect(html).not.toContain("Obligations");
    expect(html).not.toContain("permission");
  });

  it.each(["sales_manager", "salesperson"])(
    "uses the accepted operational projection for %s",
    async (role) => {
      mocks.getCurrentContext.mockResolvedValue({ membership: { role } });
      const html = await renderPage();
      expect(html).toContain("Monthly Site Review");
      expect(mocks.loadServiceObligations).toHaveBeenCalledOnce();
    },
  );

  it.each(["sales_manager", "salesperson", "finance"])(
    "does not expose Service administration to %s",
    async (role) => {
      mocks.getCurrentContext.mockResolvedValue({ membership: { role } });
      mocks.loadClientService.mockResolvedValue({
        ...service,
        canAssignOwner: false,
        canPause: false,
        canEnd: false,
      });
      const html = await renderPage();
      expect(html).not.toContain("Service administration");
      expect(mocks.loadClientServiceOwnerOptions).not.toHaveBeenCalled();
    },
  );

  it.each(["salesperson", "finance"])(
    "does not expose Obligation creation to %s",
    async (role) => {
      mocks.getCurrentContext.mockResolvedValue({ membership: { role } });
      const html = await renderPage();
      expect(html).not.toContain("New Obligation");
    },
  );

  it("rejects malformed hierarchy IDs before entity reads", async () => {
    await expect(renderPage({ serviceId: "bad" })).rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.loadClient).not.toHaveBeenCalled();
    expect(mocks.loadClientService).not.toHaveBeenCalled();
    expect(mocks.loadServiceObligations).not.toHaveBeenCalled();
  });

  it("coarsens a missing or mismatched Service without leaking labels", async () => {
    mocks.loadClientService.mockResolvedValue(null);
    await expect(renderPage()).rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.loadServiceObligations).toHaveBeenCalledOnce();
  });

  it("renders no raw IDs, pricing, or invented cadence", async () => {
    const html = await renderPage();
    const visibleText = html.replace(/<[^>]+>/g, "");
    for (const id of [clientId, serviceId, obligationId, service.serviceDefinitionId]) {
      expect(visibleText).not.toContain(id);
    }
    for (const forbidden of [
      "Price", "Billing", "every month on",
    ]) expect(html).not.toContain(forbidden);
  });
});

import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

const mocks = vi.hoisted(() => ({
  getCurrentContext: vi.fn(),
  loadClient: vi.fn(),
  loadClientContacts: vi.fn(),
  loadClientLocations: vi.fn(),
  loadClientServices: vi.fn(),
  notFound: vi.fn(() => { throw new Error("NEXT_NOT_FOUND"); }),
}));

vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));
vi.mock("@/lib/client-access", () => ({ loadClient: mocks.loadClient }));
vi.mock("@/lib/client-resources", () => ({
  loadClientContacts: mocks.loadClientContacts,
  loadClientLocations: mocks.loadClientLocations,
}));
vi.mock("@/lib/client-services", () => ({ loadClientServices: mocks.loadClientServices }));
vi.mock("next/navigation", () => ({ notFound: mocks.notFound }));

import ClientDetailPage from "./page";

const clientId = "40000000-0000-4000-8000-000000000001";
const contactId = "41000000-0000-4000-8000-000000000001";
const locationId = "42000000-0000-4000-8000-000000000001";
const serviceId = "43000000-0000-4000-8000-000000000001";

const client = {
  clientId,
  name: "Smith Plumbing",
  status: "active",
  primaryAccountOwnerDisplayName: "Sam Sales",
  hasAccountOwner: true,
  isAdvertiser: true,
  advertiserStatus: "active",
  createdAt: "2028-01-01T00:00:00.000Z",
  updatedAt: "2028-01-02T00:00:00.000Z",
  canEdit: true,
  canAssignOwner: true,
  canArchive: true,
};
const contact = {
  contactId,
  name: "Alex Smith",
  email: "alex@example.com",
  phone: "555-0100",
  purposes: ["primary", "service"],
  isPrimary: true,
  canEdit: true,
  canDelete: false,
};
const location = {
  locationId,
  addressLine1: "12 Main Street",
  addressLine2: null,
  city: "Morgantown",
  state: "WV",
  postalCode: "26501",
  purposes: ["primary", "mailing"],
  isPrimary: true,
  canEdit: true,
  canDelete: false,
};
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

async function renderPage(options: { clientId?: string; services?: string } = {}) {
  return renderToStaticMarkup(await ClientDetailPage({
    params: Promise.resolve({ clientId: options.clientId ?? clientId }),
    searchParams: Promise.resolve({ services: options.services }),
  }));
}

beforeEach(() => {
  vi.clearAllMocks();
  mocks.getCurrentContext.mockResolvedValue({ membership: { role: "owner" } });
  mocks.loadClient.mockResolvedValue(client);
  mocks.loadClientContacts.mockResolvedValue([contact]);
  mocks.loadClientLocations.mockResolvedValue([location]);
  mocks.loadClientServices.mockResolvedValue([service]);
});

describe("Client detail workspace", () => {
  it("composes exactly one Client, Contacts, Locations, and Services read", async () => {
    const html = await renderPage();
    for (const loader of [
      mocks.loadClient,
      mocks.loadClientContacts,
      mocks.loadClientLocations,
      mocks.loadClientServices,
    ]) expect(loader).toHaveBeenCalledTimes(1);
    expect(mocks.loadClient).toHaveBeenCalledWith(clientId);
    expect(mocks.loadClientServices).toHaveBeenCalledWith(clientId, "current");
    for (const value of [
      "Relationship", "Sam Sales", "Contacts", "Alex Smith", "Primary", "Service",
      "Locations", "12 Main Street", "Mailing", "Services", "Website Care", "Olivia Owner",
    ]) expect(html).toContain(value);
    expect(html).toContain(`href="/clients/${clientId}/services/${serviceId}"`);
  });

  it("loads the ended Service scope once through URL state", async () => {
    await renderPage({ services: "ended" });
    expect(mocks.loadClientServices).toHaveBeenCalledOnce();
    expect(mocks.loadClientServices).toHaveBeenCalledWith(clientId, "ended");
  });

  it("renders exact empty states without making operational claims", async () => {
    mocks.loadClientContacts.mockResolvedValue([]);
    mocks.loadClientLocations.mockResolvedValue([]);
    mocks.loadClientServices.mockResolvedValue([]);
    const html = await renderPage();
    for (const value of [
      "No contacts are currently recorded.",
      "No locations are currently recorded.",
      "No Client Services are visible in this view.",
    ]) expect(html).toContain(value);
    for (const forbidden of ["No obligations", "No work due", "All work handled"]) {
      expect(html).not.toContain(forbidden);
    }
  });

  it("supports Finance's already-filtered partial composition without hidden indicators", async () => {
    mocks.getCurrentContext.mockResolvedValue({ membership: { role: "finance" } });
    mocks.loadClientContacts.mockResolvedValue([{ ...contact, purposes: ["billing"] }]);
    const html = await renderPage();
    expect(html).toContain("Billing");
    expect(html.replace(/<[^>]+>/g, "")).not.toContain("hidden");
    expect(mocks.loadClientServices).toHaveBeenCalledTimes(1);
  });

  it("supports Salesperson scoped composition using only loader results", async () => {
    mocks.getCurrentContext.mockResolvedValue({ membership: { role: "salesperson" } });
    const html = await renderPage();
    expect(html).toContain("Smith Plumbing");
    expect(mocks.loadClient).toHaveBeenCalledTimes(1);
  });

  it("denies Designer and malformed route IDs before entity reads", async () => {
    mocks.getCurrentContext.mockResolvedValue({ membership: { role: "designer" } });
    await expect(renderPage()).rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.loadClient).not.toHaveBeenCalled();

    vi.clearAllMocks();
    mocks.getCurrentContext.mockResolvedValue({ membership: { role: "owner" } });
    await expect(renderPage({ clientId: "NOT-A-UUID" })).rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.loadClient).not.toHaveBeenCalled();
  });

  it("coarsens unauthorized or missing exact identity without rendering a breadcrumb", async () => {
    mocks.loadClient.mockResolvedValue(null);
    await expect(renderPage()).rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.loadClientContacts).toHaveBeenCalledTimes(1);
    expect(mocks.loadClientLocations).toHaveBeenCalledTimes(1);
    expect(mocks.loadClientServices).toHaveBeenCalledTimes(1);
  });

  it("does not render raw internal identifiers or hidden domain counts", async () => {
    const html = await renderPage();
    const visibleText = html.replace(/<[^>]+>/g, "");
    for (const id of [clientId, contactId, locationId, serviceId, service.serviceDefinitionId]) {
      expect(visibleText).not.toContain(id);
    }
    for (const forbidden of ["UUID", "Membership ID", "Organization ID", "obligation count", "Task count"]) {
      expect(html).not.toContain(forbidden);
    }
  });
});

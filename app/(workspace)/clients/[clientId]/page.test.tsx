import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

const mocks = vi.hoisted(() => ({
  getCurrentContext: vi.fn(),
  loadClient: vi.fn(),
  loadClientAccountOwnerOptions: vi.fn(),
  loadClientActivityTimeline: vi.fn(),
  clientActivityEvaluation: vi.fn(),
  loadClient360Summary: vi.fn(),
  loadClientContacts: vi.fn(),
  loadClientLocations: vi.fn(),
  loadClientRequests360: vi.fn(),
  loadCurrentManagedServiceContext: vi.fn(),
  loadClientServices: vi.fn(),
  loadServiceCatalog: vi.fn(),
  loadWorkspaceModuleAccess: vi.fn(),
  loadGeneralSalesClientOpportunities: vi.fn(),
  loadClientSalesServiceLineage: vi.fn(),
  notFound: vi.fn(() => { throw new Error("NEXT_NOT_FOUND"); }),
}));

vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));
vi.mock("@/lib/client-access", () => ({
  loadClient: mocks.loadClient,
  loadClientAccountOwnerOptions: mocks.loadClientAccountOwnerOptions,
}));
vi.mock("@/lib/client-360", () => ({
  loadClient360Summary: mocks.loadClient360Summary,
}));
vi.mock("@/lib/client-activity", () => ({
  loadClientActivityTimeline: mocks.loadClientActivityTimeline,
  clientActivityEvaluation: mocks.clientActivityEvaluation,
}));
vi.mock("@/lib/client-requests", async (importOriginal) => ({
  ...await importOriginal<typeof import("@/lib/client-requests")>(),
  loadClientRequests360: mocks.loadClientRequests360,
}));
vi.mock("@/lib/managed-service", () => ({
  loadCurrentManagedServiceContext: mocks.loadCurrentManagedServiceContext,
}));
vi.mock("@/lib/general-sales-opportunities", () => ({
  loadGeneralSalesClientOpportunities: mocks.loadGeneralSalesClientOpportunities,
}));
vi.mock("@/lib/client-sales-service-lineage", () => ({
  loadClientSalesServiceLineage: mocks.loadClientSalesServiceLineage,
}));
vi.mock("@/lib/client-resources", () => ({
  clientContactPurposes: ["primary", "billing", "service", "advertising"],
  clientLocationPurposes: ["primary", "billing", "mailing", "service"],
  loadClientContacts: mocks.loadClientContacts,
  loadClientLocations: mocks.loadClientLocations,
}));
vi.mock("@/lib/client-services", () => ({ loadClientServices: mocks.loadClientServices }));
vi.mock("@/lib/service-definitions", () => ({ loadServiceCatalog: mocks.loadServiceCatalog }));
vi.mock("@/lib/module-entitlements", () => ({
  loadWorkspaceModuleAccess: mocks.loadWorkspaceModuleAccess,
}));
vi.mock("@/components/clients/administration-controls", () => ({
  ClientSummaryControls: ({ client }: { client: { canEdit: boolean; canAssignOwner: boolean; canArchive: boolean } }) =>
    client.canEdit || client.canAssignOwner || client.canArchive ? <div>Client administration</div> : null,
  ContactControls: ({ contact }: { contact: { canEdit: boolean; canDelete: boolean } }) =>
    contact.canEdit || contact.canDelete ? <div>Contact administration</div> : null,
  CreateClientServiceControl: () => <div>Add Service</div>,
  CreateContactControl: () => <div>Add Contact</div>,
  CreateLocationControl: () => <div>Add Location</div>,
  LocationControls: ({ location }: { location: { canEdit: boolean; canDelete: boolean } }) =>
    location.canEdit || location.canDelete ? <div>Location administration</div> : null,
}));
vi.mock("next/navigation", () => ({
  notFound: mocks.notFound,
  useRouter: () => ({ refresh: vi.fn() }),
}));

import ClientDetailPage from "./page";
import { ApplicationQueryError } from "@/lib/query";

const clientId = "40000000-0000-4000-8000-000000000001";
const contactId = "41000000-0000-4000-8000-000000000001";
const locationId = "42000000-0000-4000-8000-000000000001";
const serviceId = "43000000-0000-4000-8000-000000000001";
const activityKey = `act1_${"a".repeat(64)}`;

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

const clientActivity = [{
  activityKey,
  kind: "contact_created",
  summary: "Client contact added.",
  contextLabel: "Client contact",
  actorCategory: "client",
  occurredAt: "2028-01-02T15:30:00.000Z",
  destination: null,
}];

async function renderPage(options: {
  clientId?: string;
  services?: string;
  activity?: string;
} = {}) {
  return renderToStaticMarkup(await ClientDetailPage({
    params: Promise.resolve({ clientId: options.clientId ?? clientId }),
    searchParams: Promise.resolve({
      services: options.services,
      activity: options.activity,
    }),
  }));
}

beforeEach(() => {
  vi.clearAllMocks();
  mocks.getCurrentContext.mockResolvedValue({ membership: { role: "owner" }, supabase: {} });
  mocks.loadCurrentManagedServiceContext.mockResolvedValue(null);
  mocks.loadWorkspaceModuleAccess.mockResolvedValue({
    clientOperations: true,
    directMail: false,
  });
  mocks.loadClient.mockResolvedValue(client);
  mocks.loadClient360Summary.mockResolvedValue({
    projection: "operational",
    serviceDeliveryEnabled: true,
    hasPrimaryContact: true,
    hasPrimaryLocation: true,
    currentServiceCount: 2,
    activeServiceCount: 1,
    activeObligationCount: 3,
    openOccurrenceCount: 1,
  });
  mocks.loadClientContacts.mockResolvedValue([contact]);
  mocks.loadClientLocations.mockResolvedValue([location]);
  mocks.loadClientRequests360.mockResolvedValue([]);
  mocks.loadClientActivityTimeline.mockResolvedValue(clientActivity);
  mocks.clientActivityEvaluation.mockReturnValue({
    organizationTimezone: "America/New_York",
    windowDays: 30,
    evaluatedActivityCount: 1,
    isTruncated: false,
    evaluationComplete: true,
  });
  mocks.loadClientServices.mockResolvedValue([service]);
  mocks.loadClientAccountOwnerOptions.mockResolvedValue([]);
  mocks.loadServiceCatalog.mockResolvedValue([]);
  mocks.loadGeneralSalesClientOpportunities.mockResolvedValue({
    opportunities: [{
      opportunityKey: `msp1_${"f".repeat(64)}`,
      title: "Website growth proposal",
      stage: "proposal",
      ownerName: "Sam Sales",
      nextAction: "Review the proposal",
      nextActionDueAt: "2028-01-03T15:00:00.000Z",
      localDueOn: "2028-01-03",
      urgency: "upcoming",
      primaryServiceName: "Website Care",
      estimatedValueCents: "250000",
      currency: "USD",
      canViewValue: true,
      version: 2,
    }],
    evaluatedOpportunityCount: 1,
    isTruncated: false,
    evaluationComplete: true,
  });
  mocks.loadClientSalesServiceLineage.mockResolvedValue({
    opportunities: [{
      opportunityKey: `msp1_${"a".repeat(64)}`,
      opportunityTitle: "Website care agreement",
      ownerName: "Sam Sales",
      wonAt: "2028-01-02T16:00:00.000Z",
      decisionOutcome: "services_confirmed",
      decisionRecordedAt: "2028-01-03T14:00:00.000Z",
      onboardingStatus: null,
      services: [{
        serviceName: "Website Care",
        onboardingStatus: "playbook_handoff_completed",
        clientServiceStatus: "active",
        playbookName: "Website Care Delivery",
        playbookVersion: 4,
        firstDueOn: "2028-01-10",
        currentObligationState: "active",
      }],
    }],
    evaluatedRowCount: 1,
    isTruncated: false,
    evaluationComplete: true,
  });
});

describe("Client detail workspace", () => {
  it("composes exactly one Client, Contacts, Locations, and Services read", async () => {
    const html = await renderPage();
    for (const loader of [
      mocks.loadClient,
      mocks.loadClient360Summary,
      mocks.loadClientContacts,
      mocks.loadClientLocations,
      mocks.loadClientServices,
      mocks.loadClientActivityTimeline,
      mocks.loadGeneralSalesClientOpportunities,
      mocks.loadClientSalesServiceLineage,
    ]) expect(loader).toHaveBeenCalledTimes(1);
    expect(mocks.loadClientAccountOwnerOptions).toHaveBeenCalledOnce();
    expect(mocks.loadServiceCatalog).toHaveBeenCalledWith("active");
    expect(mocks.loadClient).toHaveBeenCalledWith(clientId);
    expect(mocks.loadClient360Summary).toHaveBeenCalledWith(clientId);
    expect(mocks.loadClientServices).toHaveBeenCalledWith(clientId, "current");
    expect(mocks.loadClientActivityTimeline).toHaveBeenCalledWith(clientId, 30, 50);
    expect(mocks.loadClientSalesServiceLineage).toHaveBeenCalledWith(clientId);
    for (const value of [
      "Relationship", "Sam Sales", "Contacts", "Alex Smith", "Primary", "Service",
      "Locations", "12 Main Street", "Mailing", "Services", "Website Care", "Olivia Owner",
      "Client 360", "Primary contact and location recorded", "Tracked open Occurrences",
      "Guide Service onboarding", "Service Reports", "Recent Client Activity",
      "Client contact added.",
      "Sales Opportunities", "Website growth proposal", "Estimated value",
      "Won-Sale Service lineage", "Website care agreement", "Playbook version", "Website Care Delivery",
    ]) expect(html).toContain(value);
    expect(html).toContain(`href="/clients/${clientId}/services/${serviceId}"`);
  });

  it("loads the ended Service scope once through URL state", async () => {
    await renderPage({ services: "ended" });
    expect(mocks.loadClientServices).toHaveBeenCalledOnce();
    expect(mocks.loadClientServices).toHaveBeenCalledWith(clientId, "ended");
  });

  it("loads the 90-day timeline and preserves independent URL scopes", async () => {
    mocks.clientActivityEvaluation.mockReturnValue({
      organizationTimezone: "America/New_York",
      windowDays: 90,
      evaluatedActivityCount: 1,
      isTruncated: false,
      evaluationComplete: true,
    });
    const html = await renderPage({ services: "ended", activity: "90" });
    expect(mocks.loadClientActivityTimeline).toHaveBeenCalledOnce();
    expect(mocks.loadClientActivityTimeline).toHaveBeenCalledWith(clientId, 90, 50);
    expect(html).toContain(`href="/clients/${clientId}?services=ended"`);
    expect(html).toContain(
      `href="/clients/${clientId}?services=ended&amp;activity=90"`,
    );
    expect(html).toContain(`href="/clients/${clientId}?activity=90"`);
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
    mocks.loadClient.mockResolvedValue({ ...client, canEdit: false, canAssignOwner: false, canArchive: false });
    mocks.loadClientContacts.mockResolvedValue([{ ...contact, purposes: ["billing"], canEdit: false, canDelete: false }]);
    mocks.loadClientLocations.mockResolvedValue([{ ...location, canEdit: false, canDelete: false }]);
    mocks.loadClient360Summary.mockResolvedValue({
      projection: "commercial",
      serviceDeliveryEnabled: true,
      hasPrimaryContact: null,
      hasPrimaryLocation: null,
      currentServiceCount: 2,
      activeServiceCount: 1,
      activeObligationCount: null,
      openOccurrenceCount: null,
    });
    const html = await renderPage();
    expect(html).toContain("Billing");
    expect(html.replace(/<[^>]+>/g, "")).not.toContain("hidden");
    expect(mocks.loadClientServices).toHaveBeenCalledTimes(1);
    expect(mocks.loadClientActivityTimeline).not.toHaveBeenCalled();
    expect(mocks.loadGeneralSalesClientOpportunities).not.toHaveBeenCalled();
    expect(mocks.loadClientSalesServiceLineage).not.toHaveBeenCalled();
    expect(html).not.toContain("Recent Client Activity");
    expect(html).not.toContain("Client administration");
    expect(html).not.toContain("Add Contact");
    expect(html).not.toContain("Add Location");
    expect(html).not.toContain("Add Service");
    expect(html).not.toContain("Guide Service onboarding");
    expect(mocks.loadClientAccountOwnerOptions).not.toHaveBeenCalled();
    expect(mocks.loadServiceCatalog).not.toHaveBeenCalled();
    expect(html).toContain("commercial Service facts");
    expect(html).not.toContain("Tracked open Occurrences");
    expect(html).not.toContain("Relationship setup");
  });

  it("supports Salesperson scoped composition using only loader results", async () => {
    mocks.getCurrentContext.mockResolvedValue({ membership: { role: "salesperson" } });
    const html = await renderPage();
    expect(html).toContain("Smith Plumbing");
    expect(mocks.loadClient).toHaveBeenCalledTimes(1);
    expect(mocks.loadClientActivityTimeline).not.toHaveBeenCalled();
    expect(mocks.loadGeneralSalesClientOpportunities).not.toHaveBeenCalled();
    expect(mocks.loadClientSalesServiceLineage).not.toHaveBeenCalled();
    expect(html).not.toContain("Recent Client Activity");
  });

  it("keeps Client Core visible without loading or rendering Service Delivery", async () => {
    mocks.loadWorkspaceModuleAccess.mockResolvedValue({
      clientOperations: false,
      directMail: true,
    });
    mocks.loadClient360Summary.mockResolvedValue({
      projection: "operational",
      serviceDeliveryEnabled: false,
      hasPrimaryContact: true,
      hasPrimaryLocation: true,
      currentServiceCount: null,
      activeServiceCount: null,
      activeObligationCount: null,
      openOccurrenceCount: null,
    });
    const html = await renderPage();
    expect(html).toContain("Smith Plumbing");
    expect(html).toContain("Contacts");
    expect(html).toContain("Locations");
    expect(html).not.toContain("Guide Service onboarding");
    expect(html).not.toContain("Current Services");
    expect(html).not.toContain("Services visible");
    expect(mocks.loadClientServices).not.toHaveBeenCalled();
    expect(mocks.loadServiceCatalog).not.toHaveBeenCalled();
    expect(mocks.loadGeneralSalesClientOpportunities).toHaveBeenCalledWith(clientId);
    expect(mocks.loadClientSalesServiceLineage).not.toHaveBeenCalled();
    expect(html).toContain("Sales Opportunities");
    expect(html).not.toContain("Won-Sale Service lineage");
    expect(html).not.toContain("Website care agreement");
  });

  it("keeps delegated Client Core visible without the Client Requests scope", async () => {
    mocks.loadCurrentManagedServiceContext.mockResolvedValueOnce({
      providerName: "Northstar Managed Services",
      clientName: "Smith Plumbing",
      effectiveRole: "administrator",
      scopes: ["client_core", "service_delivery"],
    });

    const html = await renderPage();

    expect(html).toContain("Smith Plumbing");
    expect(html).toContain("Contacts");
    expect(html).toContain("Services");
    expect(html).not.toContain("Client Requests");
    expect(html).not.toContain("Service Reports");
    expect(mocks.loadClientRequests360).not.toHaveBeenCalled();
    expect(mocks.loadClientActivityTimeline).toHaveBeenCalledWith(clientId, 30, 50);
    expect(html).toContain("Recent Client Activity");
    expect(mocks.loadGeneralSalesClientOpportunities).not.toHaveBeenCalled();
    expect(mocks.loadClientSalesServiceLineage).not.toHaveBeenCalled();
  });

  it("keeps delegated Sales evidence without loading Service lineage when its scope is absent", async () => {
    mocks.loadCurrentManagedServiceContext.mockResolvedValueOnce({
      providerName: "Northstar Managed Services",
      clientName: "Smith Plumbing",
      effectiveRole: "administrator",
      scopes: ["client_core", "sales"],
    });
    const html = await renderPage();
    expect(mocks.loadGeneralSalesClientOpportunities).toHaveBeenCalledWith(clientId);
    expect(mocks.loadClientSalesServiceLineage).not.toHaveBeenCalled();
    expect(html).toContain("Sales Opportunities");
    expect(html).toContain("Website growth proposal");
    expect(html).not.toContain("Won-Sale Service lineage");
    expect(html).not.toContain("Website care agreement");
  });

  it("loads Service lineage for a managed Sales operator with Service Delivery scope", async () => {
    mocks.loadCurrentManagedServiceContext.mockResolvedValueOnce({
      providerName: "Northstar Managed Services",
      clientName: "Smith Plumbing",
      effectiveRole: "administrator",
      scopes: ["client_core", "sales", "service_delivery"],
    });

    const html = await renderPage();

    expect(mocks.loadGeneralSalesClientOpportunities).toHaveBeenCalledWith(clientId);
    expect(mocks.loadClientSalesServiceLineage).toHaveBeenCalledWith(clientId);
    expect(html).toContain("Sales Opportunities");
    expect(html).toContain("Won-Sale Service lineage");
  });

  it("keeps managed Sales evidence without lineage when Client Operations is disabled", async () => {
    mocks.loadWorkspaceModuleAccess.mockResolvedValue({
      clientOperations: false,
      directMail: true,
    });
    mocks.loadClient360Summary.mockResolvedValue({
      projection: "operational",
      serviceDeliveryEnabled: false,
      hasPrimaryContact: true,
      hasPrimaryLocation: true,
      currentServiceCount: null,
      activeServiceCount: null,
      activeObligationCount: null,
      openOccurrenceCount: null,
    });
    mocks.loadCurrentManagedServiceContext.mockResolvedValueOnce({
      providerName: "Northstar Managed Services",
      clientName: "Smith Plumbing",
      effectiveRole: "administrator",
      scopes: ["client_core", "sales", "service_delivery"],
    });

    const html = await renderPage();

    expect(mocks.loadGeneralSalesClientOpportunities).toHaveBeenCalledWith(clientId);
    expect(mocks.loadClientSalesServiceLineage).not.toHaveBeenCalled();
    expect(html).toContain("Sales Opportunities");
    expect(html).toContain("Website growth proposal");
    expect(html).not.toContain("Won-Sale Service lineage");
    expect(html).not.toContain("Website care agreement");
  });

  it("keeps core and Sales evidence visible when optional Service lineage is unavailable", async () => {
    mocks.loadClientSalesServiceLineage.mockRejectedValueOnce(
      new ApplicationQueryError("private lineage operation"),
    );

    const html = await renderPage();

    expect(mocks.notFound).not.toHaveBeenCalled();
    expect(html).toContain("Client 360");
    expect(html).toContain("Smith Plumbing");
    expect(html).toContain("Sales Opportunities");
    expect(html).toContain("Website growth proposal");
    expect(html).not.toContain("Won-Sale Service lineage");
    expect(html).not.toContain("Website care agreement");
    expect(html).not.toContain("private lineage operation");
    expect(html).not.toContain("APPLICATION_QUERY_FAILED");
  });

  it("shows Service Reports only for a fully scoped managed operator", async () => {
    mocks.loadCurrentManagedServiceContext.mockResolvedValueOnce({
      providerName: "Northstar Managed Services",
      clientName: "Smith Plumbing",
      effectiveRole: "administrator",
      scopes: ["reporting", "client_core", "service_delivery", "client_requests"],
    });

    const html = await renderPage();

    expect(html).toContain("Service Reports");
    expect(html).toContain('href="/client-service-reports"');
  });

  it("denies Designer and malformed route IDs before entity reads", async () => {
    mocks.getCurrentContext.mockResolvedValue({ membership: { role: "designer" } });
    await expect(renderPage()).rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.loadClient).not.toHaveBeenCalled();
    expect(mocks.loadClient360Summary).not.toHaveBeenCalled();

    vi.clearAllMocks();
    mocks.getCurrentContext.mockResolvedValue({ membership: { role: "owner" } });
    await expect(renderPage({ clientId: "NOT-A-UUID" })).rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.loadClient).not.toHaveBeenCalled();
    expect(mocks.loadClient360Summary).not.toHaveBeenCalled();
  });

  it("coarsens unauthorized or missing exact identity without rendering a breadcrumb", async () => {
    mocks.loadClient.mockResolvedValue(null);
    await expect(renderPage()).rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.loadClientContacts).toHaveBeenCalledTimes(1);
    expect(mocks.loadClientLocations).toHaveBeenCalledTimes(1);
    expect(mocks.loadClientServices).toHaveBeenCalledTimes(1);
  });

  it("coarsens a missing Client 360 projection without rendering partial Client data", async () => {
    mocks.loadClient360Summary.mockResolvedValue(null);
    await expect(renderPage()).rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.notFound).toHaveBeenCalledOnce();
  });

  it("does not render raw internal identifiers or hidden domain counts", async () => {
    const html = await renderPage();
    const visibleText = html.replace(/<[^>]+>/g, "");
    for (const id of [clientId, contactId, locationId, serviceId, service.serviceDefinitionId]) {
      expect(visibleText).not.toContain(id);
    }
    expect(visibleText).not.toContain(activityKey);
    for (const forbidden of ["UUID", "Membership ID", "Organization ID", "obligation count", "Task count"]) {
      expect(html).not.toContain(forbidden);
    }
  });
});

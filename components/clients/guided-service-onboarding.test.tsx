import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  clientServiceControls: vi.fn(),
  obligationControls: vi.fn(),
}));

vi.mock("@/components/clients/administration-controls", () => ({
  ClientServiceControls: (props: unknown) => {
    mocks.clientServiceControls(props);
    return <div>Activate selected Service</div>;
  },
  CreateClientServiceControl: () => <div>Add catalog Service</div>,
  CreateContactControl: () => <div>Add primary Contact</div>,
  CreateLocationControl: () => <div>Add primary Location</div>,
}));
vi.mock("@/components/clients/service-obligation-controls", () => ({
  CreateServiceObligationControl: () => <div>Create delivery Obligation</div>,
  ServiceObligationControls: (props: unknown) => {
    mocks.obligationControls(props);
    return <div>Activate delivery Obligation</div>;
  },
}));
vi.mock("@/components/clients/service-occurrence-controls", () => ({
  MaterializeServiceOccurrencesControl: () => <div>Materialize first work</div>,
}));

import { GuidedServiceOnboarding } from "./guided-service-onboarding";

const clientId = "50000000-0000-4000-8000-000000000001";
const serviceId = "51000000-0000-4000-8000-000000000001";
const obligationId = "52000000-0000-4000-8000-000000000001";
const definition = {
  serviceCode: "website_care",
  name: "Website Care",
  description: null,
  status: "active" as const,
  createdAt: "2028-01-01T00:00:00.000Z",
  updatedAt: "2028-01-01T00:00:00.000Z",
  canEdit: true,
  canActivate: false,
  canRetire: true,
};
const draftService = {
  clientServiceId: serviceId,
  serviceDefinitionId: "53000000-0000-4000-8000-000000000001",
  serviceCode: "website_care",
  serviceName: "Website Care",
  status: "draft" as const,
  startedOn: null,
  endedOn: null,
  primaryOwnerDisplayName: null,
  hasPrimaryOwner: false,
  primaryOwnerInactive: false,
  createdAt: "2028-01-01T00:00:00.000Z",
  updatedAt: "2028-01-01T00:00:00.000Z",
  canAssignOwner: true,
  canActivate: false,
  canPause: false,
  canResume: false,
  canEnd: true,
};
const draftObligation = {
  serviceObligationId: obligationId,
  code: "weekly_review",
  title: "Weekly review",
  description: null,
  status: "draft" as const,
  scheduleType: "weekly" as const,
  anchorOn: "2028-01-01",
  nextDueOn: "2028-01-01",
  createdAt: "2028-01-01T00:00:00.000Z",
  updatedAt: "2028-01-01T00:00:00.000Z",
  canEdit: true,
  canActivate: true,
  canRetire: true,
};

beforeEach(() => vi.clearAllMocks());

describe("guided Client Service onboarding", () => {
  it("derives incomplete stages and composes accepted setup controls", () => {
    const html = renderToStaticMarkup(<GuidedServiceOnboarding
      clientId={clientId}
      summary={{
        projection: "operational",
        serviceDeliveryEnabled: true,
        hasPrimaryContact: false,
        hasPrimaryLocation: false,
        currentServiceCount: 1,
        activeServiceCount: 0,
        activeObligationCount: 0,
        openOccurrenceCount: 0,
      }}
      serviceDefinitions={[definition]}
      services={[{ service: draftService, obligations: [draftObligation] }]}
      ownerOptions={[]}
      canManageOccurrences
    />);
    for (const value of [
      "1 of 5 stages ready", "Add primary Contact", "Add primary Location",
      "Add catalog Service", "Activate selected Service",
      "Activate delivery Obligation", "Activate an Obligation in stage 4",
    ]) expect(html).toContain(value);
    expect(mocks.clientServiceControls).toHaveBeenCalledWith(expect.objectContaining({ activationOnly: true }));
    expect(mocks.obligationControls).toHaveBeenCalledWith(expect.objectContaining({ activationOnly: true }));
    expect(html).not.toContain("No attention required");
  });

  it("shows explicit materialization without claiming unmaterialized work is healthy", () => {
    const activeService = {
      ...draftService,
      status: "active" as const,
      startedOn: "2028-01-01",
      primaryOwnerDisplayName: "Olivia Owner",
      hasPrimaryOwner: true,
      canActivate: false,
      canPause: true,
    };
    const activeObligation = {
      ...draftObligation,
      status: "active" as const,
      canActivate: false,
    };
    const html = renderToStaticMarkup(<GuidedServiceOnboarding
      clientId={clientId}
      summary={{
        projection: "operational",
        serviceDeliveryEnabled: true,
        hasPrimaryContact: true,
        hasPrimaryLocation: true,
        currentServiceCount: 1,
        activeServiceCount: 1,
        activeObligationCount: 1,
        openOccurrenceCount: 0,
      }}
      serviceDefinitions={[definition]}
      services={[{ service: activeService, obligations: [activeObligation] }]}
      ownerOptions={[]}
      canManageOccurrences
    />);
    expect(html).toContain("4 of 5 stages ready");
    expect(html).toContain("No materialized open Occurrence is currently shown");
    expect(html).toContain("Materialize first work");
    expect(html).not.toContain("No work due");
  });

  it("renders completion destinations and no visible identifiers", () => {
    const html = renderToStaticMarkup(<GuidedServiceOnboarding
      clientId={clientId}
      summary={{
        projection: "operational",
        serviceDeliveryEnabled: true,
        hasPrimaryContact: true,
        hasPrimaryLocation: true,
        currentServiceCount: 1,
        activeServiceCount: 1,
        activeObligationCount: 1,
        openOccurrenceCount: 2,
      }}
      serviceDefinitions={[]}
      services={[]}
      ownerOptions={[]}
      canManageOccurrences={false}
    />);
    expect(html).toContain("5 of 5 stages ready");
    expect(html).toContain("Open Command Center");
    expect(html).toContain("Return to Client 360");
    expect(html.replace(/<[^>]+>/g, "")).not.toContain(clientId);
  });

  it("does not offer materialization beneath a paused Client Service", () => {
    const html = renderToStaticMarkup(<GuidedServiceOnboarding
      clientId={clientId}
      summary={{
        projection: "operational",
        serviceDeliveryEnabled: true,
        hasPrimaryContact: true,
        hasPrimaryLocation: true,
        currentServiceCount: 1,
        activeServiceCount: 0,
        activeObligationCount: 0,
        openOccurrenceCount: 0,
      }}
      serviceDefinitions={[definition]}
      services={[{
        service: { ...draftService, status: "paused", canEnd: true },
        obligations: [{ ...draftObligation, status: "active", canActivate: false }],
      }]}
      ownerOptions={[]}
      canManageOccurrences
    />);
    expect(html).toContain("Activate an Obligation in stage 4 before materializing delivery work.");
    expect(html).not.toContain("Materialize first work");
  });
});

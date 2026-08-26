import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  loadLeads: vi.fn(), loadAssignees: vi.fn(), loadOwners: vi.fn(), loadServices: vi.fn(),
  loadFirstUse: vi.fn(),
  notFound: vi.fn(() => { throw new Error("NEXT_NOT_FOUND"); }),
}));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/managed-leads", () => ({
  loadManagedLeads: mocks.loadLeads,
  loadManagedLeadAssignees: mocks.loadAssignees,
}));
vi.mock("@/lib/general-sales-opportunities", () => ({
  loadGeneralSalesOpportunityOwners: mocks.loadOwners,
  loadGeneralSalesOpportunityServices: mocks.loadServices,
}));
vi.mock("@/lib/managed-sales-first-use", () => ({
  loadManagedSalesFirstUse: mocks.loadFirstUse,
}));
vi.mock("@/components/pipeline/managed-sales-first-use", () => ({
  ManagedSalesFirstUsePanel: ({ readiness }: {
    readiness: { currentStep: string };
  }) => <div>Launch guidance: {readiness.currentStep}</div>,
}));
vi.mock("@/components/pipeline/managed-lead-workspace", () => ({
  ManagedLeadWorkspace: ({ snapshot, assignees, conversionOwners, conversionServices }: {
    snapshot: { leads: Array<{ businessName: string }> };
    assignees: Array<{ assigneeName: string }>;
    conversionOwners: Array<{ ownerName: string }>;
    conversionServices: Array<{ serviceName: string }>;
  }) => <div>{snapshot.leads[0]?.businessName} / {assignees[0]?.assigneeName} / {conversionOwners[0]?.ownerName} / {conversionServices[0]?.serviceName}</div>,
}));
vi.mock("next/navigation", () => ({ notFound: mocks.notFound }));

import ManagedLeadsPage from "./page";

beforeEach(() => {
  vi.clearAllMocks();
  mocks.loadLeads.mockResolvedValue({
    leads: [{ businessName: "Atlas Dental" }],
    evaluatedLeadCount: 1, isTruncated: false, evaluationComplete: true,
  });
  mocks.loadAssignees.mockResolvedValue([{ assigneeName: "Pat Operator" }]);
  mocks.loadOwners.mockResolvedValue([{ ownerName: "Pat Sales" }]);
  mocks.loadServices.mockResolvedValue([{ serviceName: "Growth Strategy" }]);
  mocks.loadFirstUse.mockResolvedValue({ currentStep: "add_first_lead" });
});

describe("managed leads page", () => {
  it("loads both authoritative projections and renders the direct-route workspace", async () => {
    const html = renderToStaticMarkup(await ManagedLeadsPage());
    expect(html).toContain("Managed sales");
    expect(html).toContain("Lead Intake and Follow-Up");
    expect(html).toContain("Every lead has an owner and a next step");
    expect(html).toContain("Launch guidance: add_first_lead");
    expect(html).toContain("Atlas Dental / Pat Operator / Pat Sales / Growth Strategy");
    expect(mocks.loadLeads).toHaveBeenCalledOnce();
    expect(mocks.loadAssignees).toHaveBeenCalledOnce();
    expect(mocks.loadOwners).toHaveBeenCalledOnce();
    expect(mocks.loadServices).toHaveBeenCalledOnce();
    expect(mocks.loadFirstUse).toHaveBeenCalledOnce();
  });

  it.each([
    "lead projection",
    "assignee projection",
    "owner projection",
    "Service projection",
    "first-use projection",
  ])(
    "coarsens %s failures to the same not-found boundary",
    async (source) => {
      if (source === "lead projection") {
        mocks.loadLeads.mockRejectedValueOnce(new Error("private database detail"));
      } else {
        if (source === "assignee projection") {
          mocks.loadAssignees.mockRejectedValueOnce(new Error("private relationship detail"));
        } else if (source === "owner projection") {
          mocks.loadOwners.mockRejectedValueOnce(new Error("private owner detail"));
        } else if (source === "first-use projection") {
          mocks.loadFirstUse.mockRejectedValueOnce(new Error("private readiness detail"));
        } else {
          mocks.loadServices.mockRejectedValueOnce(new Error("private Service detail"));
        }
      }
      await expect(ManagedLeadsPage()).rejects.toThrow("NEXT_NOT_FOUND");
      expect(mocks.notFound).toHaveBeenCalledOnce();
    },
  );
});

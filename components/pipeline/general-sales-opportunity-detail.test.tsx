// @vitest-environment jsdom

import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";

vi.mock("next/navigation", () => ({ useRouter: () => ({ refresh: vi.fn() }) }));
vi.mock("@/app/general-sales-opportunity-actions", () => ({
  updateGeneralSalesOpportunityAction: vi.fn(),
  updateGeneralSalesOpportunityDetailAction: vi.fn(),
  winGeneralSalesOpportunityAction: vi.fn(),
}));
vi.mock("react", async (importOriginal) => {
  const actual = await importOriginal<typeof import("react")>();
  return { ...actual, useSyncExternalStore: () => true };
});

import { GeneralSalesOpportunityDetailWorkspace } from "./general-sales-opportunity-detail";

const key = (letter: string) => `msp1_${letter.repeat(64)}`;
const detail = {
  opportunityKey: key("a"),
  title: "Website growth proposal",
  partyKind: "client" as const,
  partyName: "Atlas Dental",
  stage: "proposal" as const,
  ownerKey: key("b"),
  ownerName: "Sam Sales",
  nextAction: "Review proposal",
  nextActionDueAt: "2026-08-27T14:30:00.000Z",
  localDueOn: "2026-08-27",
  urgency: "upcoming" as const,
  primaryServiceKey: key("c"),
  primaryServiceName: "Website Care",
  additionalServiceKeys: [],
  serviceNames: ["Website Care"],
  estimatedValueCents: "250000",
  currency: "USD",
  canViewValue: true,
  version: 2,
  sourceType: "managed_lead" as const,
  sourceLeadKey: key("d"),
  sourceLeadLabel: "Atlas Dental Lead",
  validTransitions: ["decision", "lost"] as const,
  blockers: [],
  history: [{
    eventType: "updated" as const,
    stage: "proposal" as const,
    ownerName: "Sam Sales",
    nextAction: "Review proposal",
    nextActionDueAt: "2026-08-27T14:30:00.000Z",
    serviceNames: ["Website Care"],
    estimatedValueCents: "250000",
    currency: "USD",
    version: 2,
    occurredAt: "2026-08-24T14:30:00.000Z",
  }],
  historyCount: 1,
  historyTruncated: false,
  evaluationComplete: true,
};
const wonClientReview = {
  linkedClientKey: null,
  linkedClientName: null,
  candidates: [],
  candidateCount: 0,
  exactMatchCount: 0,
  isTruncated: false,
  evaluationComplete: true,
};

afterEach(cleanup);

describe("Focused General Opportunity workspace", () => {
  it("renders safe lineage, projected value, history, and valid actions", () => {
    const { container } = render(<GeneralSalesOpportunityDetailWorkspace
      detail={{ ...detail, validTransitions: [...detail.validTransitions] }}
      clients={[]}
      owners={[{ ownerKey: key("b"), ownerName: "Sam Sales", effectiveRole: "sales_manager", isCurrentActor: true }]}
      services={[{ serviceKey: key("c"), serviceName: "Website Care" }]}
      wonClientReview={wonClientReview}
    />);
    for (const value of [
      "Website growth proposal", "Atlas Dental", "Review proposal",
      "Estimated value, not realized revenue", "Atlas Dental Lead",
      "Save Opportunity details", "Advance to Decision", "Mark Lost",
      "Immutable Opportunity history",
    ]) expect(screen.getAllByText(value, { exact: false }).length).toBeGreaterThan(0);
    expect(container.textContent).not.toMatch(/organization_id|assignment_id|operation_id/i);
  });

  it("keeps terminal Opportunities read-only", () => {
    render(<GeneralSalesOpportunityDetailWorkspace detail={{
      ...detail, stage: "won", urgency: "terminal", nextAction: null,
      nextActionDueAt: null, localDueOn: null, validTransitions: [],
      blockers: ["terminal"],
    }} clients={[]} owners={[]} services={[]} wonClientReview={wonClientReview} />);
    expect(screen.getAllByText("Terminal", { exact: false }).length).toBeGreaterThan(0);
    expect(screen.queryByText("Save Opportunity details")).toBeNull();
    expect(screen.queryByText("Mark Lost")).toBeNull();
  });

  it("requires an explicit existing, new, or investigate decision before Won", () => {
    const { container } = render(<GeneralSalesOpportunityDetailWorkspace detail={{
      ...detail,
      partyKind: "prospect",
      partyName: "Atlas Dental Prospect",
      stage: "decision",
      validTransitions: ["won", "lost"],
      blockers: ["client_required_for_won"],
    }} clients={[{ clientKey: key("e"), clientName: "Atlas Dental" }]} owners={[{
      ownerKey: key("b"), ownerName: "Sam Sales",
      effectiveRole: "sales_manager", isCurrentActor: true,
    }]} services={[]} wonClientReview={{
      ...wonClientReview,
      candidates: [{
        clientKey: key("e"), clientName: "Atlas Dental",
        isExactNameMatch: true,
      }],
      candidateCount: 1,
      exactMatchCount: 1,
    }} />);
    for (const value of [
      "Choose the customer this sale belongs to.",
      "A similar customer may already exist.",
      "Use this customer and mark Won",
      "Create a separate customer",
      "Cancel and investigate",
    ]) expect(screen.getAllByText(value, { exact: false }).length).toBeGreaterThan(0);
    expect(screen.queryByText("Advance to Won")).toBeNull();
    expect(container.textContent).not.toMatch(/organization_id|operation_id|msp1_/i);
  });
});

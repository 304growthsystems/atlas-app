// @vitest-environment jsdom

import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it } from "vitest";

import { SalesOpportunityAttentionSection } from "./sales-opportunity-attention-section";

const opportunity = {
  opportunityKey: `msp1_${"e".repeat(64)}`,
  title: "Fictional growth proposal",
  partyName: "Atlas Dental",
  stage: "proposal" as const,
  ownerName: "Sam Sales",
  nextAction: "Review the proposal",
  nextActionDueAt: "2026-08-24T15:00:00.000Z",
  urgency: "overdue" as const,
  primaryServiceName: "Website Care",
  additionalServiceCount: 0,
  estimatedValueCents: null,
  currency: null,
  canViewValue: true,
  version: 2,
};

afterEach(cleanup);

describe("Sales Opportunity dashboard attention", () => {
  it("renders safe focused next actions", () => {
    const { container } = render(<SalesOpportunityAttentionSection snapshot={{
      opportunities: [opportunity], evaluatedOpportunityCount: 1,
      isTruncated: false, evaluationComplete: true,
    }} available />);
    expect(screen.getByText("Fictional growth proposal")).toBeTruthy();
    expect(screen.getByRole("link", { name: "Open Opportunity" }).getAttribute("href"))
      .toBe(`/sales-opportunities/${opportunity.opportunityKey}`);
    expect(container.textContent).not.toMatch(/estimated|currency|organization_id/i);
  });

  it("does not convert incomplete absence into a healthy claim", () => {
    render(<SalesOpportunityAttentionSection snapshot={{
      opportunities: [], evaluatedOpportunityCount: 0,
      isTruncated: false, evaluationComplete: false,
    }} available={false} />);
    expect(screen.getByText(/Opportunity attention is incomplete/)).toBeTruthy();
    expect(screen.queryByText("No active General Opportunities need attention.")).toBeNull();
  });
});

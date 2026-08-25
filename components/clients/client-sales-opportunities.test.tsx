// @vitest-environment jsdom

import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it } from "vitest";

import { ClientSalesOpportunities } from "./client-sales-opportunities";

const opportunity = {
  opportunityKey: `msp1_${"f".repeat(64)}`,
  title: "Website growth proposal",
  stage: "proposal" as const,
  ownerName: "Sam Sales",
  nextAction: "Review proposal",
  nextActionDueAt: "2028-01-03T15:00:00.000Z",
  localDueOn: "2028-01-03",
  urgency: "upcoming" as const,
  primaryServiceName: "Website Care",
  estimatedValueCents: "250000",
  currency: "USD",
  canViewValue: true,
  version: 2,
};

afterEach(cleanup);

describe("Client 360 Sales Opportunities", () => {
  it("labels projected value accurately and exposes opaque focus only", () => {
    const { container } = render(<ClientSalesOpportunities snapshot={{
      opportunities: [opportunity], evaluatedOpportunityCount: 1,
      isTruncated: false, evaluationComplete: true,
    }} />);
    expect(screen.getByText("Website growth proposal")).toBeTruthy();
    expect(screen.getByText("Estimated value:", { exact: false })).toBeTruthy();
    expect(screen.getByRole("link", { name: "Open Opportunity" }).getAttribute("href"))
      .toBe(`/sales-opportunities/${opportunity.opportunityKey}`);
    expect(container.textContent).not.toMatch(/revenue generated|ROI|organization_id/i);
  });

  it("does not claim complete absence when evaluation is incomplete", () => {
    render(<ClientSalesOpportunities snapshot={{
      opportunities: [], evaluatedOpportunityCount: 0,
      isTruncated: false, evaluationComplete: false,
    }} />);
    expect(screen.getByText(/Sales evidence is incomplete/)).toBeTruthy();
    expect(screen.queryByText(/No General Opportunities are linked/)).toBeNull();
  });
});

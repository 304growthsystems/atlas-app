// @vitest-environment jsdom

import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ useActionState: vi.fn() }));
vi.mock("@/app/managed-sales-opportunity-portfolio-actions", () => ({
  enterManagedSalesOpportunityPortfolioItem: vi.fn(),
}));
vi.mock("react", async (importOriginal) => {
  const actual = await importOriginal<typeof import("react")>();
  return { ...actual, useActionState: mocks.useActionState };
});

import { ManagedSalesOpportunityPortfolioSection } from "./managed-sales-opportunity-portfolio-section";

const item = {
  itemKey: `msp1_${"a".repeat(64)}`,
  queue: "sales_action_required" as const,
  urgency: "overdue" as const,
  responsibility: "provider_operator" as const,
  managedClientName: "Fictional Dental Group",
  partyName: "Atlas Dental",
  title: "Website growth proposal",
  stage: "proposal" as const,
  ownerName: "Managed sales owner",
  nextAction: "Review the proposal",
  nextActionDueAt: "2026-08-24T15:00:00.000Z",
  primaryServiceName: "Website Care",
  correlation: "converted_lead" as const,
};
const portfolio = {
  items: [item], evaluatedRelationshipCount: 1, evaluatedOpportunityCount: 1,
  isApplicable: true, isTruncated: false, evaluationComplete: true,
  resultsComplete: true,
};

beforeEach(() => mocks.useActionState.mockReturnValue([{}, vi.fn(), false]));
afterEach(cleanup);

describe("Managed Opportunity Portfolio section", () => {
  it("renders safe actionable evidence without commercial data or opaque keys", () => {
    const { container } = render(<ManagedSalesOpportunityPortfolioSection
      portfolio={portfolio} items={[item]} filtered={false}
    />);
    for (const text of [
      "Managed Opportunity Attention", "Fictional Dental Group", "Atlas Dental",
      "Website growth proposal", "Review the proposal", "Open Opportunity", "Converted Lead",
    ]) expect(screen.getByText(text, { exact: false })).toBeTruthy();
    expect(container.textContent).not.toContain(item.itemKey);
    expect(container.textContent).not.toMatch(/estimated|currency|email|phone/i);
  });

  it("distinguishes non-applicable and incomplete states", () => {
    const { rerender } = render(<ManagedSalesOpportunityPortfolioSection
      portfolio={{ ...portfolio, items: [], isApplicable: false }} items={[]} filtered={false}
    />);
    expect(screen.getByText(/Not applicable without a current delegated Sales assignment/))
      .toBeTruthy();
    rerender(<ManagedSalesOpportunityPortfolioSection portfolio={{
      ...portfolio, items: [], evaluationComplete: false, resultsComplete: false,
    }} items={[]} filtered={false} />);
    expect(screen.getByText(/Opportunity attention is incomplete/)).toBeTruthy();
    expect(screen.getByText(/completeness is not confirmed/)).toBeTruthy();
  });
});

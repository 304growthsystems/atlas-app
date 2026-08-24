// @vitest-environment jsdom

import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ useActionState: vi.fn() }));
vi.mock("@/app/managed-lead-portfolio-actions", () => ({
  enterManagedLeadPortfolioItem: vi.fn(),
}));
vi.mock("react", async (importOriginal) => {
  const actual = await importOriginal<typeof import("react")>();
  return { ...actual, useActionState: mocks.useActionState };
});

import { ManagedLeadPortfolioSection } from "./managed-lead-portfolio-section";

const itemKey = `msp1_${"a".repeat(64)}`;
const item = {
  itemKey,
  queue: "human_action_required" as const,
  urgency: "overdue" as const,
  responsibility: "provider_operator" as const,
  managedClientName: "Fictional Dental Group",
  businessName: "Atlas Dental",
  sourceLabel: "Referral",
  attention: "follow_up_overdue" as const,
  assignedOperatorName: "Pat Operator",
  stage: "follow_up" as const,
  nextFollowUpOn: "2026-08-23",
};
const portfolio = {
  items: [item],
  evaluatedRelationshipCount: 1,
  evaluatedLeadCount: 1,
  isApplicable: true,
  isTruncated: false,
  evaluationComplete: true,
  resultsComplete: true,
};

beforeEach(() => {
  vi.clearAllMocks();
  mocks.useActionState.mockReturnValue([{}, vi.fn(), false]);
});
afterEach(cleanup);

describe("Managed Lead Portfolio section", () => {
  it("renders minimal actionable attention without contact context", () => {
    const { container } = render(
      <ManagedLeadPortfolioSection portfolio={portfolio} items={[item]} filtered={false} />,
    );
    for (const text of [
      "Managed Lead Attention", "Atlas Dental", "Fictional Dental Group",
      "Pat Operator", "Open managed lead",
    ]) expect(screen.getByText(text, { exact: false })).toBeTruthy();
    expect(screen.getByText("Overdue", { exact: true })).toBeTruthy();
    expect(container.textContent).not.toContain(itemKey);
    expect(container.textContent).toContain("Source: Referral");
    expect(container.textContent).not.toMatch(/email|phone|contact|context/i);
  });

  it("renders explicit non-applicability without a false empty claim", () => {
    render(<ManagedLeadPortfolioSection portfolio={{
      ...portfolio,
      items: [],
      evaluatedRelationshipCount: 0,
      evaluatedLeadCount: 0,
      isApplicable: false,
    }} items={[]} filtered={false} />);
    expect(screen.getByText(/Not applicable without a current delegated Sales assignment/))
      .toBeTruthy();
    expect(screen.queryByText(/No managed leads need attention/)).toBeNull();
  });

  it("distinguishes filtered empty from incomplete evaluation", () => {
    const { rerender } = render(
      <ManagedLeadPortfolioSection portfolio={portfolio} items={[]} filtered />,
    );
    expect(screen.getByText(/No managed leads match the current filters/)).toBeTruthy();
    rerender(<ManagedLeadPortfolioSection portfolio={{
      ...portfolio,
      items: [],
      evaluationComplete: false,
      resultsComplete: false,
    }} items={[]} filtered={false} />);
    expect(screen.getByText(/Lead attention is incomplete/)).toBeTruthy();
    expect(screen.getByText(/completeness is not confirmed/)).toBeTruthy();
  });
});

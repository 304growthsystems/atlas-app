// @vitest-environment jsdom

import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ useActionState: vi.fn() }));
vi.mock("@/app/won-sale-onboarding-portfolio-actions", () => ({
  enterProviderWonSaleOnboardingPortfolioItem: vi.fn(),
}));
vi.mock("react", async (importOriginal) => {
  const actual = await importOriginal<typeof import("react")>();
  return { ...actual, useActionState: mocks.useActionState };
});

import { WonSaleOnboardingPortfolioSection } from "./won-sale-onboarding-portfolio-section";

const item = {
  itemKey: `msp1_${"a".repeat(64)}`,
  opportunityTitle: "Website growth agreement",
  clientName: "Fictional Harbor Dental",
  wonVersion: 4,
  state: "partially_handed_off" as const,
  soldServiceCount: 2,
  handoffCount: 1,
  operationalDetailsAvailable: true,
};
const portfolio = {
  items: [item], evaluatedRelationshipCount: 1, evaluatedOpportunityCount: 1,
  isApplicable: true, isTruncated: false, evaluationComplete: true,
  resultsComplete: true,
};

beforeEach(() => mocks.useActionState.mockReturnValue([{}, vi.fn(), false]));
afterEach(cleanup);

describe("Won-Sale onboarding Managed Portfolio section", () => {
  it("shows dual-scope progress and submits the opaque provider item", () => {
    const { container } = render(<WonSaleOnboardingPortfolioSection
      portfolio={portfolio} items={[item]} filtered={false}
    />);
    expect(screen.getByText("Partially handed off")).toBeTruthy();
    expect(screen.getByText("1 of 2 sold Services handed off")).toBeTruthy();
    expect(screen.getByRole("button", { name: "Open Opportunity" })).toBeTruthy();
    expect(container.querySelector('input[name="itemKey"]')?.getAttribute("value"))
      .toBe(item.itemKey);
    expect(container.querySelector("a")).toBeNull();
  });

  it("reduces a Sales-only row to a coarse blocker without counts", () => {
    const blocked = {
      ...item,
      state: "services_confirmed" as const,
      handoffCount: null,
      operationalDetailsAvailable: false,
    };
    render(<WonSaleOnboardingPortfolioSection
      portfolio={{ ...portfolio, items: [blocked] }} items={[blocked]} filtered={false}
    />);
    expect(screen.getByText("Onboarding blocked")).toBeTruthy();
    expect(screen.getByText(/authorized Service Delivery operator/)).toBeTruthy();
    expect(screen.queryByText(/1 of 2/)).toBeNull();
  });

  it("preserves decision-required action without Service counts", () => {
    const decision = {
      ...item,
      state: "decision_required" as const,
      soldServiceCount: 0,
      handoffCount: null,
      operationalDetailsAvailable: false,
    };
    render(<WonSaleOnboardingPortfolioSection
      portfolio={{ ...portfolio, items: [decision] }} items={[decision]} filtered={false}
    />);
    expect(screen.getByText("Onboarding decision required")).toBeTruthy();
    expect(screen.getByText(/Record whether this won sale requires/)).toBeTruthy();
    expect(screen.getByRole("button", { name: "Open Opportunity" })).toBeTruthy();
  });

  it("distinguishes filtered, terminal, and non-applicable empty states", () => {
    const { rerender } = render(<WonSaleOnboardingPortfolioSection
      portfolio={portfolio} items={[]} filtered
    />);
    expect(screen.getByText(/match the current filters/)).toBeTruthy();
    rerender(<WonSaleOnboardingPortfolioSection
      portfolio={{ ...portfolio, items: [], evaluatedOpportunityCount: 0 }} items={[]} filtered={false}
    />);
    expect(screen.getByText(/No-onboarding and completed outcomes are terminal/)).toBeTruthy();
    rerender(<WonSaleOnboardingPortfolioSection
      portfolio={{ ...portfolio, items: [], isApplicable: false }} items={[]} filtered={false}
    />);
    expect(screen.getByText(/Not applicable without a current delegated Sales assignment/))
      .toBeTruthy();
  });
});

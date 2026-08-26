// @vitest-environment jsdom

import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it } from "vitest";

import { WonSaleOnboardingAttentionSection } from "./won-sale-onboarding-attention-section";

const portfolio = {
  items: [{ opportunityKey: `msp1_${"b".repeat(64)}`, opportunityTitle: "Fictional growth agreement", clientName: "Fictional Client", wonVersion: 3, state: "services_confirmed" as const, soldServiceCount: 2, handoffCount: 0, operationalDetailsAvailable: true }],
  evaluatedCount: 1, isTruncated: false, evaluationComplete: true, resultsComplete: true,
};

afterEach(cleanup);

describe("Won-Sale onboarding dashboard attention", () => {
  it("shows confirmed sold Service progress to dual-authorized operators", () => {
    render(<WonSaleOnboardingAttentionSection portfolio={portfolio} available operationalDetails />);
    expect(screen.getByText("Sold Services confirmed")).toBeTruthy();
    expect(screen.getByText("0 of 2 sold Services handed off")).toBeTruthy();
  });

  it("redacts operational counts for sales-only scope", () => {
    render(<WonSaleOnboardingAttentionSection portfolio={portfolio} available operationalDetails={false} />);
    expect(screen.getByText("Service Delivery review required")).toBeTruthy();
    expect(screen.queryByText(/0 of 2/)).toBeNull();
  });

  it("does not convert unavailable evidence into health", () => {
    render(<WonSaleOnboardingAttentionSection portfolio={{ ...portfolio, items: [], evaluationComplete: false, resultsComplete: false }} available={false} operationalDetails={false} />);
    expect(screen.getByText(/unavailable or incomplete/)).toBeTruthy();
    expect(screen.queryByText(/No won sales require/)).toBeNull();
  });
});

import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  context: vi.fn(),
  loadManagedContext: vi.fn(),
  loadPortfolio: vi.fn(),
  loadRequestPortfolio: vi.fn(),
  loadLeadPortfolio: vi.fn(),
  loadOpportunityPortfolio: vi.fn(),
  loadOnboardingPortfolio: vi.fn(),
  notFound: vi.fn(() => { throw new Error("NEXT_NOT_FOUND"); }),
  useActionState: vi.fn(),
}));

vi.mock("server-only", () => ({}));
vi.mock("react", async (importOriginal) => {
  const actual = await importOriginal<typeof import("react")>();
  return { ...actual, useActionState: mocks.useActionState };
});
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));
vi.mock("@/lib/managed-service", async (importOriginal) => ({
  ...await importOriginal<typeof import("@/lib/managed-service")>(),
  loadCurrentManagedServiceContext: mocks.loadManagedContext,
}));
vi.mock("@/lib/managed-client-portfolio", async (importOriginal) => ({
  ...await importOriginal<typeof import("@/lib/managed-client-portfolio")>(),
  loadManagedClientPortfolio: mocks.loadPortfolio,
}));
vi.mock("@/lib/client-requests", async (importOriginal) => ({
  ...await importOriginal<typeof import("@/lib/client-requests")>(),
  loadManagedClientRequestPortfolio: mocks.loadRequestPortfolio,
  managedClientRequestPortfolioEvaluation: (rows: unknown[]) => ({
    evaluatedRelationshipCount: 2,
    evaluatedRequestCount: rows.length,
    isTruncated: false,
    evaluationComplete: true,
  }),
}));
vi.mock("@/lib/managed-lead-portfolio", async (importOriginal) => ({
  ...await importOriginal<typeof import("@/lib/managed-lead-portfolio")>(),
  loadManagedLeadPortfolio: mocks.loadLeadPortfolio,
}));
vi.mock("@/lib/managed-sales-opportunity-portfolio", async (importOriginal) => ({
  ...await importOriginal<typeof import("@/lib/managed-sales-opportunity-portfolio")>(),
  loadManagedSalesOpportunityPortfolio: mocks.loadOpportunityPortfolio,
}));
vi.mock("@/lib/won-sale-onboarding-portfolio", () => ({
  loadProviderWonSaleOnboardingPortfolio: mocks.loadOnboardingPortfolio,
}));
vi.mock("next/navigation", () => ({ notFound: mocks.notFound }));

import ManagedPortfolioPage from "./page";

const itemKey = `msp1_${"a".repeat(64)}`;
const item = {
  itemKey,
  queue: "human_action_required" as const,
  urgency: "overdue" as const,
  responsibility: "provider_operator" as const,
  managedClientName: "Fictional Dental Group",
  clientName: "Downtown Practice",
  serviceName: "Website Care",
  workTitle: "Review weekly website health",
  reason: "Materialized Service work is overdue.",
  assignedOperatorName: "Pat Operator",
  scheduledOn: "2026-08-20",
};
const leadItem = {
  itemKey: `msp1_${"c".repeat(64)}`,
  queue: "human_action_required" as const,
  urgency: "overdue" as const,
  responsibility: "provider_operator" as const,
  managedClientName: "Fictional Dental Group",
  businessName: "Atlas Dental",
  sourceLabel: "Referral",
  attention: "follow_up_overdue" as const,
  assignedOperatorName: "Pat Operator",
  stage: "follow_up" as const,
  nextFollowUpOn: "2026-08-20",
};
const opportunityItem = {
  itemKey: `msp1_${"d".repeat(64)}`,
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

beforeEach(() => {
  vi.clearAllMocks();
  mocks.useActionState.mockReturnValue([{}, vi.fn(), false]);
  mocks.context.mockResolvedValue({ supabase: { rpc: vi.fn() } });
  mocks.loadManagedContext.mockResolvedValue(null);
  mocks.loadRequestPortfolio.mockResolvedValue([]);
  mocks.loadLeadPortfolio.mockResolvedValue({
    items: [leadItem],
    evaluatedRelationshipCount: 1,
    evaluatedLeadCount: 1,
    isApplicable: true,
    isTruncated: false,
    evaluationComplete: true,
    resultsComplete: true,
  });
  mocks.loadOpportunityPortfolio.mockResolvedValue({
    items: [opportunityItem],
    evaluatedRelationshipCount: 1,
    evaluatedOpportunityCount: 1,
    isApplicable: true,
    isTruncated: false,
    evaluationComplete: true,
    resultsComplete: true,
  });
  mocks.loadOnboardingPortfolio.mockResolvedValue({
    items: [{
      itemKey: `msp1_${"e".repeat(64)}`,
      opportunityTitle: "Won website agreement",
      clientName: "Fictional Dental Group",
      wonVersion: 4,
      state: "services_confirmed",
      soldServiceCount: 2,
      handoffCount: 0,
      operationalDetailsAvailable: true,
    }],
    evaluatedRelationshipCount: 1,
    evaluatedOpportunityCount: 1,
    isApplicable: true,
    isTruncated: false,
    evaluationComplete: true,
    resultsComplete: true,
  });
  mocks.loadPortfolio.mockResolvedValue({
    items: [item, {
      ...item,
      itemKey: `msp1_${"b".repeat(64)}`,
      queue: "upcoming",
      urgency: "upcoming",
      managedClientName: "Fictional Auto Group",
      workTitle: "Prepare monthly Service review",
      scheduledOn: "2026-08-25",
    }],
    evaluatedRelationshipCount: 2,
    evaluatedServiceQueueCount: 2,
    isTruncated: false,
    evaluationComplete: true,
    resultsComplete: true,
  });
});

describe("Managed Client Portfolio page", () => {
  it("renders authoritative sections, safe filters, responsibility, and focused entry", async () => {
    const html = renderToStaticMarkup(await ManagedPortfolioPage({ searchParams: Promise.resolve({}) }));
    for (const label of [
      "Human Action Required", "Waiting on Client", "Waiting on External Party",
      "Upcoming", "Recently Completed", "Fictional Dental Group", "Fictional Auto Group",
      "Pat Operator", "304 responsible", "Open exact work", "Filter authorized results",
      "Managed Lead Attention", "Atlas Dental", "Open managed lead", "1 leads",
      "Managed Opportunity Attention", "Website growth proposal", "Open Opportunity",
      "1 opportunities", "Opportunity owner", "Opportunity stage",
      "Won-Sale Onboarding Attention", "Won website agreement", "Sold Services confirmed",
      "0 of 2 sold Services handed off",
    ]) expect(html).toContain(label);
    expect(html).not.toContain("No assigned managed Clients need attention");
    expect(html).not.toMatch(/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/i);
    expect(html).not.toMatch(/organization_id|relationship_id|assignment_id|membership_id/i);
  });

  it("applies presentation-only filters over the authorized snapshot", async () => {
    const html = renderToStaticMarkup(await ManagedPortfolioPage({
      searchParams: Promise.resolve({ client: "Fictional Auto Group" }),
    }));
    expect(html).toContain("Fictional Auto Group");
    expect(html).not.toContain("Review weekly website health</h3>");
    expect(html).not.toContain("Won website agreement");
    expect(mocks.loadPortfolio).toHaveBeenCalledTimes(1);
    expect(mocks.loadOnboardingPortfolio).toHaveBeenCalledWith(expect.anything());
  });

  it("claims healthy only for a complete evaluated nonempty relationship set", async () => {
    mocks.loadPortfolio.mockResolvedValueOnce({
      items: [], evaluatedRelationshipCount: 2, evaluatedServiceQueueCount: 2,
      isTruncated: false, evaluationComplete: true, resultsComplete: true,
    });
    mocks.loadLeadPortfolio.mockResolvedValueOnce({
      items: [], evaluatedRelationshipCount: 1, evaluatedLeadCount: 0,
      isApplicable: true, isTruncated: false,
      evaluationComplete: true, resultsComplete: true,
    });
    mocks.loadOpportunityPortfolio.mockResolvedValueOnce({
      items: [], evaluatedRelationshipCount: 1, evaluatedOpportunityCount: 0,
      isApplicable: true, isTruncated: false,
      evaluationComplete: true, resultsComplete: true,
    });
    mocks.loadOnboardingPortfolio.mockResolvedValueOnce({
      items: [], evaluatedRelationshipCount: 1, evaluatedOpportunityCount: 0,
      isApplicable: true, isTruncated: false,
      evaluationComplete: true, resultsComplete: true,
    });
    const html = renderToStaticMarkup(await ManagedPortfolioPage({ searchParams: Promise.resolve({}) }));
    expect(html).toContain("No assigned managed Clients need attention");
    expect(html).toContain("supported Service, Client Request, Managed Lead, and applicable Opportunity queue");
  });

  it("never claims health for incomplete, truncated, failed, or zero-assignment evaluation", async () => {
    mocks.loadPortfolio.mockResolvedValueOnce({
      items: [], evaluatedRelationshipCount: 2, evaluatedServiceQueueCount: 1,
      isTruncated: false, evaluationComplete: false, resultsComplete: false,
    });
    let html = renderToStaticMarkup(await ManagedPortfolioPage({ searchParams: Promise.resolve({}) }));
    expect(html).toContain("Portfolio results are incomplete");
    expect(html).not.toContain("No assigned managed Clients need attention");

    mocks.loadPortfolio.mockRejectedValueOnce(new Error("private SQL detail"));
    html = renderToStaticMarkup(await ManagedPortfolioPage({ searchParams: Promise.resolve({}) }));
    expect(html).toContain("Portfolio results are unavailable");
    expect(html).not.toContain("private SQL detail");
  });

  it("isolates a rejected onboarding source without hiding established evidence", async () => {
    mocks.loadOnboardingPortfolio.mockRejectedValueOnce(
      new Error("private SQL organization_id=secret"),
    );
    const html = renderToStaticMarkup(await ManagedPortfolioPage({
      searchParams: Promise.resolve({}),
    }));
    for (const evidence of [
      "Review weekly website health",
      "Prepare monthly Service review",
      "Atlas Dental",
      "Website growth proposal",
      "Portfolio results are incomplete",
      "Won-Sale onboarding",
      "Unavailable",
      "Won-Sale onboarding attention is incomplete",
    ]) expect(html).toContain(evidence);
    expect(html).not.toContain("Portfolio results are unavailable");
    expect(html).not.toContain("No assigned managed Clients need attention");
    expect(html).not.toContain("Not applicable without a current delegated Sales assignment");
    expect(html).not.toContain("No won sales require an onboarding decision or Service handoff");
    expect(html).not.toMatch(/private SQL|organization_id=secret/i);
  });

  it.each([
    ["Request", mocks.loadRequestPortfolio],
    ["Lead", mocks.loadLeadPortfolio],
    ["Opportunity", mocks.loadOpportunityPortfolio],
  ])("keeps page-wide fail-closed behavior for an established %s source", async (_, loader) => {
    loader.mockRejectedValueOnce(new Error("private SQL organization_id=secret"));
    const html = renderToStaticMarkup(await ManagedPortfolioPage({
      searchParams: Promise.resolve({}),
    }));
    expect(html).toContain("Portfolio results are unavailable");
    expect(html).not.toContain("Review weekly website health");
    expect(html).not.toMatch(/private SQL|organization_id=secret/i);
  });

  it("makes Sales explicitly non-applicable without weakening other completeness", async () => {
    mocks.loadLeadPortfolio.mockResolvedValueOnce({
      items: [], evaluatedRelationshipCount: 0, evaluatedLeadCount: 0,
      isApplicable: false, isTruncated: false,
      evaluationComplete: true, resultsComplete: true,
    });
    mocks.loadOpportunityPortfolio.mockResolvedValueOnce({
      items: [], evaluatedRelationshipCount: 0, evaluatedOpportunityCount: 0,
      isApplicable: false, isTruncated: false,
      evaluationComplete: true, resultsComplete: true,
    });
    mocks.loadOnboardingPortfolio.mockResolvedValueOnce({
      items: [], evaluatedRelationshipCount: 0, evaluatedOpportunityCount: 0,
      isApplicable: false, isTruncated: false,
      evaluationComplete: true, resultsComplete: true,
    });
    const html = renderToStaticMarkup(await ManagedPortfolioPage({ searchParams: Promise.resolve({}) }));
    expect(html).toContain("Not applicable without a current delegated Sales assignment");
    expect(html).toContain("Service queues evaluated");
  });

  it("denies Portfolio rendering from an already selected managed Client", async () => {
    mocks.loadManagedContext.mockResolvedValueOnce({
      providerName: "304 Growth Systems",
      clientName: "Fictional Dental Group",
      effectiveRole: "administrator",
      scopes: ["service_delivery"],
    });
    await expect(ManagedPortfolioPage({ searchParams: Promise.resolve({}) }))
      .rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.loadPortfolio).not.toHaveBeenCalled();
    expect(mocks.loadLeadPortfolio).not.toHaveBeenCalled();
    expect(mocks.loadOpportunityPortfolio).not.toHaveBeenCalled();
    expect(mocks.loadOnboardingPortfolio).not.toHaveBeenCalled();
  });
});

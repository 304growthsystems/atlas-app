import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  context: vi.fn(),
  loadManagedContext: vi.fn(),
  loadPortfolio: vi.fn(),
  loadRequestPortfolio: vi.fn(),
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

beforeEach(() => {
  vi.clearAllMocks();
  mocks.useActionState.mockReturnValue([{}, vi.fn(), false]);
  mocks.context.mockResolvedValue({ supabase: { rpc: vi.fn() } });
  mocks.loadManagedContext.mockResolvedValue(null);
  mocks.loadRequestPortfolio.mockResolvedValue([]);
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
    expect(mocks.loadPortfolio).toHaveBeenCalledTimes(1);
  });

  it("claims healthy only for a complete evaluated nonempty relationship set", async () => {
    mocks.loadPortfolio.mockResolvedValueOnce({
      items: [], evaluatedRelationshipCount: 2, evaluatedServiceQueueCount: 2,
      isTruncated: false, evaluationComplete: true, resultsComplete: true,
    });
    const html = renderToStaticMarkup(await ManagedPortfolioPage({ searchParams: Promise.resolve({}) }));
    expect(html).toContain("No assigned managed Clients need attention");
    expect(html).toContain("supported Service and Client Request queue");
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
  });
});

import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  detail: vi.fn(), clients: vi.fn(), owners: vi.fn(), services: vi.fn(), review: vi.fn(),
  notFound: vi.fn(() => { throw new Error("NEXT_NOT_FOUND"); }),
}));
vi.mock("server-only", () => ({}));
vi.mock("next/navigation", () => ({
  notFound: mocks.notFound,
  useRouter: () => ({ refresh: vi.fn() }),
}));
vi.mock("@/lib/general-sales-opportunities", () => ({
  loadGeneralSalesOpportunityDetail: mocks.detail,
  loadGeneralSalesOpportunityClients: mocks.clients,
  loadGeneralSalesOpportunityOwners: mocks.owners,
  loadGeneralSalesOpportunityServices: mocks.services,
  loadGeneralSalesWonClientReview: mocks.review,
}));
vi.mock("@/components/pipeline/general-sales-opportunity-detail", () => ({
  GeneralSalesOpportunityDetailWorkspace: ({ detail }: { detail: { title: string } }) => <div>{detail.title}</div>,
}));

import GeneralSalesOpportunityDetailPage from "./page";

const opportunityKey = `msp1_${"a".repeat(64)}`;

beforeEach(() => {
  vi.clearAllMocks();
  mocks.detail.mockResolvedValue({ title: "Website growth proposal" });
  mocks.clients.mockResolvedValue([]);
  mocks.owners.mockResolvedValue([]);
  mocks.services.mockResolvedValue([]);
  mocks.review.mockResolvedValue({ candidates: [] });
});

describe("Focused Opportunity page", () => {
  it("loads the exact opaque destination and safe options", async () => {
    const html = renderToStaticMarkup(await GeneralSalesOpportunityDetailPage({
      params: Promise.resolve({ opportunityKey }),
    }));
    expect(html).toContain("Focused Opportunity");
    expect(html).toContain("Website growth proposal");
    expect(mocks.detail).toHaveBeenCalledWith(opportunityKey);
    expect(mocks.review).toHaveBeenCalledWith(opportunityKey);
  });

  it("fails closed for malformed and unavailable destinations", async () => {
    await expect(GeneralSalesOpportunityDetailPage({
      params: Promise.resolve({ opportunityKey: "msp1_forged" }),
    })).rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.detail).not.toHaveBeenCalled();

    mocks.detail.mockRejectedValueOnce(new Error("private SQL"));
    await expect(GeneralSalesOpportunityDetailPage({
      params: Promise.resolve({ opportunityKey }),
    })).rejects.toThrow("NEXT_NOT_FOUND");
  });
});

import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  detail: vi.fn(), clients: vi.fn(), owners: vi.fn(), services: vi.fn(), review: vi.fn(),
  onboarding: vi.fn(), handoff: vi.fn(),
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
vi.mock("@/components/pipeline/won-sale-service-onboarding", () => ({
  WonSaleServiceOnboarding: ({ status }: { status: { clientName: string } }) => <div>{status.clientName} onboarding</div>,
}));
vi.mock("@/lib/won-sale-service-onboarding", () => ({
  loadWonSaleOnboardingStatus: mocks.onboarding,
  loadWonSaleHandoffOption: mocks.handoff,
}));

import GeneralSalesOpportunityDetailPage from "./page";

const opportunityKey = `msp1_${"a".repeat(64)}`;

beforeEach(() => {
  vi.clearAllMocks();
  mocks.detail.mockResolvedValue({ title: "Website growth proposal", stage: "proposal" });
  mocks.clients.mockResolvedValue([]);
  mocks.owners.mockResolvedValue([]);
  mocks.services.mockResolvedValue([]);
  mocks.review.mockResolvedValue({ candidates: [] });
  mocks.onboarding.mockResolvedValue({ clientName: "Fictional Harbor Dental", services: [] });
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
    expect(mocks.onboarding).not.toHaveBeenCalled();
  });

  it("loads authoritative onboarding and eligible handoff options only after Won", async () => {
    mocks.detail.mockResolvedValueOnce({ title: "Website growth agreement", stage: "won" });
    mocks.onboarding.mockResolvedValueOnce({
      clientName: "Fictional Harbor Dental",
      services: [{ serviceKey: `msp1_${"b".repeat(64)}`, isConfirmedSold: true, handoffCompleted: false }],
    });
    mocks.handoff.mockResolvedValueOnce({ serviceName: "Website Care" });
    const html = renderToStaticMarkup(await GeneralSalesOpportunityDetailPage({
      params: Promise.resolve({ opportunityKey }),
    }));
    expect(html).toContain("Fictional Harbor Dental onboarding");
    expect(mocks.onboarding).toHaveBeenCalledWith(opportunityKey);
    expect(mocks.handoff).toHaveBeenCalledWith(opportunityKey, `msp1_${"b".repeat(64)}`);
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

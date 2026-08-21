import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  context: vi.fn(),
  loadPipeline: vi.fn(),
  redirect: vi.fn(() => { throw new Error("NEXT_REDIRECT"); }),
}));

vi.mock("server-only", () => ({}));
vi.mock("@/components/application-shell/direct-mail-boundary", () => ({
  requireDirectMailAccess: vi.fn().mockResolvedValue(undefined),
}));
vi.mock("next/navigation", () => ({ redirect: mocks.redirect }));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));
vi.mock("@/lib/renewal-pipeline", () => ({
  loadRenewalPipeline: mocks.loadPipeline,
}));

import Campaigns from "./page";

const opportunityKey = `cc1_${"a".repeat(64)}`;
const sellingId = "10000000-0000-4000-8000-000000000001";
const historicalId = "10000000-0000-4000-8000-000000000002";
const campaigns = [
  {
    id: sellingId,
    name: "Fall Guide",
    territory: "North",
    status: "selling",
    publication_date: "2027-10-01",
  },
  {
    id: historicalId,
    name: "Spring Guide",
    territory: "South",
    status: "completed",
    publication_date: "2026-04-01",
  },
];

beforeEach(() => {
  vi.clearAllMocks();
  const order = vi.fn().mockResolvedValue({ data: campaigns, error: null });
  const eq = vi.fn(() => ({ order }));
  const select = vi.fn(() => ({ eq }));
  mocks.context.mockResolvedValue({
    organizationId: "20000000-0000-4000-8000-000000000001",
    membership: { role: "sales_manager" },
    supabase: {
      from: vi.fn(() => ({ select })),
      rpc: vi.fn().mockResolvedValue({ data: [], error: null }),
    },
  });
  mocks.loadPipeline.mockResolvedValue({
    candidates: [],
    activeOpportunities: [{ opportunityKey, stage: "renewal_due" }],
  });
});

describe("Campaign renewal destination chooser", () => {
  it("forwards only an authoritative active focus to selling Campaigns", async () => {
    const html = renderToStaticMarkup(await Campaigns({
      searchParams: Promise.resolve({ renewal: opportunityKey }),
    }));

    expect(html).toContain("Choose a selling Campaign");
    expect(html).toContain(`/campaigns/${sellingId}?renewal=${opportunityKey}`);
    expect(html).not.toContain(`/campaigns/${historicalId}?renewal=`);
    expect(html).toContain("Historical Campaign - not a renewal destination");
  });

  it("fails closed for a forged or stale opaque focus", async () => {
    mocks.loadPipeline.mockResolvedValue({ candidates: [], activeOpportunities: [] });

    const html = renderToStaticMarkup(await Campaigns({
      searchParams: Promise.resolve({ renewal: opportunityKey }),
    }));

    expect(html).not.toContain("Choose a selling Campaign");
    expect(html).not.toContain(opportunityKey);
    expect(html).toContain(`/campaigns/${sellingId}`);
    expect(html).toContain(`/campaigns/${historicalId}`);
  });

  it("does not restart a reserved Opportunity", async () => {
    mocks.loadPipeline.mockResolvedValue({
      candidates: [],
      activeOpportunities: [{ opportunityKey, stage: "reserved" }],
    });

    const html = renderToStaticMarkup(await Campaigns({
      searchParams: Promise.resolve({ renewal: opportunityKey }),
    }));

    expect(html).not.toContain("Choose a selling Campaign");
    expect(html).not.toContain(opportunityKey);
  });

  it("resolves an opaque reserved-work destination server-side", async () => {
    const context = await mocks.context();
    context.supabase.rpc.mockResolvedValue({
      data: [{ campaign_id: sellingId }],
      error: null,
    });
    mocks.context.mockResolvedValue(context);
    const destinationKey = `ccn1_${"d".repeat(64)}`;

    await expect(Campaigns({
      searchParams: Promise.resolve({ destination: destinationKey }),
    })).rejects.toThrow("NEXT_REDIRECT");

    expect(context.supabase.rpc).toHaveBeenCalledWith(
      "resolve_renewal_campaign_navigation",
      {
        p_org_id: "20000000-0000-4000-8000-000000000001",
        p_campaign_key: destinationKey,
      },
    );
    expect(mocks.redirect).toHaveBeenCalledWith(`/campaigns/${sellingId}`);
  });
});

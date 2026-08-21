import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ load: vi.fn() }));

vi.mock("@/components/application-shell/direct-mail-boundary", () => ({
  requireDirectMailAccess: vi.fn().mockResolvedValue(undefined),
}));

vi.mock("@/lib/renewal-pipeline", () => ({
  loadRenewalPipeline: mocks.load,
}));
vi.mock("@/components/pipeline/start-renewal-follow-up", () => ({
  StartRenewalFollowUp: ({ advertiserName }: { advertiserName: string }) => (
    <form aria-label={`Start renewal for ${advertiserName}`}>
      <input type="date" aria-label="Next follow-up date" />
      <button type="submit">Start renewal follow-up</button>
    </form>
  ),
}));

import PipelinePage from "./page";

const candidateKey = `ccn1_${"a".repeat(64)}`;
const opportunityKey = `cc1_${"b".repeat(64)}`;
const rawIdentifier = "00000000-0000-4000-8000-000000000123";
const targetCampaignId = "20000000-0000-4000-8000-000000000001";
const targetCampaignKey = `ccn1_${"d".repeat(64)}`;
const pipeline = {
  candidates: [{
    candidateKey,
    advertiserName: "Atlas Dental",
    sourceCampaignName: "Summer Guide",
    completedAt: "2026-08-19T14:00:00.000Z",
    suggestedOwnerName: "Morgan Lee",
    queueScope: "organization" as const,
    hasOutstandingReceivable: true,
  }],
  activeOpportunities: [{
    opportunityKey,
    advertiserName: "Acme Bakery",
    sourceCampaignName: "Spring Guide",
    stage: "renewal_due" as const,
    nextFollowUpOn: "2026-08-25",
    assignedOwnerName: "Taylor Reed",
    campaignKey: null,
  }],
};

beforeEach(() => {
  vi.clearAllMocks();
  mocks.load.mockResolvedValue(pipeline);
});

describe("sales renewal pipeline page", () => {
  it("renders active work and derived candidates without identifiers or amounts", async () => {
    const html = renderToStaticMarkup(await PipelinePage({
      searchParams: Promise.resolve({}),
    }));

    expect(html).toContain("Active renewal Opportunities");
    expect(html).toContain("Acme Bakery");
    expect(html).toContain("Renewal Due");
    expect(html).toContain("Atlas Dental");
    expect(html).toContain("Summer Guide");
    expect(html).toContain("Collections stay separate and continue in Payments");
    expect(html).not.toContain(candidateKey);
    expect(html).toContain(`/campaigns?renewal=${opportunityKey}`);
    expect(html).not.toContain(rawIdentifier);
    expect(html).not.toMatch(/\$\s*\d|\bcents\b|\b\d+\.\d{2}\b/i);
  });

  it("marks only an exact opaque Command Center focus", async () => {
    const focused = renderToStaticMarkup(await PipelinePage({
      searchParams: Promise.resolve({ focus: candidateKey }),
    }));
    expect(focused).toContain("Opened from Command Center");

    const tampered = renderToStaticMarkup(await PipelinePage({
      searchParams: Promise.resolve({ focus: rawIdentifier }),
    }));
    expect(tampered).not.toContain("Opened from Command Center");
    expect(tampered).not.toContain(rawIdentifier);
  });

  it("renders healthy semantics for an authoritative empty pipeline", async () => {
    mocks.load.mockResolvedValue({ candidates: [], activeOpportunities: [] });
    const html = renderToStaticMarkup(await PipelinePage({
      searchParams: Promise.resolve({}),
    }));

    expect(html).toContain("No renewal attention required");
    expect(html).toContain("current role and Organization");
    expect(html).not.toContain("Opened from Command Center");
  });

  it("transitions reserved renewal work into the existing Campaign sale workflow", async () => {
    mocks.load.mockResolvedValue({
      candidates: [],
      activeOpportunities: [{
        ...pipeline.activeOpportunities[0],
        stage: "reserved",
        campaignKey: targetCampaignKey,
      }],
    });
    const html = renderToStaticMarkup(await PipelinePage({
      searchParams: Promise.resolve({}),
    }));

    expect(html).toContain("Reservation started");
    expect(html).not.toContain(`/campaigns?renewal=${opportunityKey}`);
    expect(html).toContain(`/campaigns?destination=${targetCampaignKey}`);
    expect(html).not.toContain(targetCampaignId);
  });
});

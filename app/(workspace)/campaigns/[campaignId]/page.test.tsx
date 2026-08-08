import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

import type { CampaignProductionReadinessViewModel } from "@/lib/view-models/campaign-production-readiness";

import type { CampaignDetailPageData } from "./data";

const mocks = vi.hoisted(() => ({
  loadCampaignDetailPageData: vi.fn(),
  loadCampaignProductionReadiness: vi.fn(),
  releaseForm: vi.fn(),
  statusControl: vi.fn(),
  campaignCancellationControl: vi.fn(),
  cancellationControl: vi.fn(),
  reserveForm: vi.fn(),
}));

vi.mock("./data", () => ({
  loadCampaignDetailPageData: mocks.loadCampaignDetailPageData,
}));
vi.mock("@/lib/query", () => ({
  loadCampaignProductionReadiness: mocks.loadCampaignProductionReadiness,
}));
vi.mock("@/components/campaigns/release-campaign-to-ready-for-print-form", () => ({
  ReleaseCampaignToReadyForPrintForm: (props: unknown) => {
    mocks.releaseForm(props);
    return <div>Mock controlled campaign release</div>;
  },
}));
vi.mock("@/components/campaigns/management-controls", () => ({
  StatusControl: (props: { next: string[]; currentStatus?: string }) => {
    mocks.statusControl(props);
    return <div>Generic transitions: {props.next.join(",")}</div>;
  },
  CampaignCancellationControl: (props: unknown) => {
    mocks.campaignCancellationControl(props);
    return <div>Campaign cancellation control</div>;
  },
  CancellationControl: (props: unknown) => {
    mocks.cancellationControl(props);
    return <div>Placement cancellation control</div>;
  },
}));
vi.mock("@/components/campaigns/reserve-form", () => ({
  ReserveForm: (props: unknown) => {
    mocks.reserveForm(props);
    return <div>Reserve slot control</div>;
  },
}));

import CampaignDetail from "./page";

const campaignId = "50000000-0000-4000-8000-000000000001";
const releaseTimestamp = "Aug 6, 2026, 5:45 PM UTC";

function detailData(
  overrides: Partial<CampaignDetailPageData> = {},
): CampaignDetailPageData {
  return {
    campaign: {
      id: campaignId,
      name: "Spring Mailer",
      territory: "Ohio",
      status: "proofing",
      product_type: "mailer",
      publication_date: "2026-09-01",
      mailing_quantity: 1000,
      configured_slot_count: 2,
      standard_slot_price_cents: 25000,
      estimated_printing_cost_cents: 12000,
      estimated_postage_cost_cents: 8000,
      category_exclusivity_enabled: true,
      sales_deadline: "2026-08-01",
      artwork_deadline: "2026-08-08",
      proof_deadline: "2026-08-12",
      print_deadline: "2026-08-20",
      currency: "USD",
    },
    slots: [
      {
        id: "51000000-0000-4000-8000-000000000001",
        identifier: "A-01",
        side_or_section: "Front",
        status: "sold",
        standard_price_cents: 25000,
      },
      {
        id: "51000000-0000-4000-8000-000000000002",
        identifier: "A-02",
        side_or_section: "Back",
        status: "available",
        standard_price_cents: 25000,
      },
    ],
    advertisers: [{ id: "52000000-0000-4000-8000-000000000001", name: "Atlas Dental" }],
    placements: [
      {
        id: "53000000-0000-4000-8000-000000000001",
        campaign_slot_id: "51000000-0000-4000-8000-000000000001",
        sale_price_cents: 25000,
        status: "confirmed",
        advertisers: { name: "Atlas Dental" },
        opportunities: { stage: "closed_won" },
      },
    ],
    membershipRole: "owner",
    ...overrides,
  };
}

function readiness(
  overrides: Partial<CampaignProductionReadinessViewModel> = {},
): CampaignProductionReadinessViewModel {
  return {
    campaignId,
    campaignStatus: "proofing",
    counts: {
      configuredSlots: 2,
      actualSlots: 2,
      eligiblePlacements: 1,
      artworkReadyPlacements: 1,
      financiallyReadyPlacements: 1,
    },
    composition: { ready: true },
    artwork: { ready: true },
    financial: { ready: true },
    overallReady: true,
    evidenceConflictDetected: false,
    blocker: {
      code: null,
      label: null,
      explanation: null,
    },
    released: {
      present: false,
      releasedAt: null,
      releasedAtDisplay: null,
    },
    ...overrides,
  };
}

async function renderPage() {
  return renderToStaticMarkup(
    await CampaignDetail({ params: Promise.resolve({ campaignId }) }),
  );
}

beforeEach(() => {
  vi.clearAllMocks();
  mocks.loadCampaignDetailPageData.mockResolvedValue(detailData());
  mocks.loadCampaignProductionReadiness.mockResolvedValue(readiness());
});

describe("campaign detail page", () => {
  it("calls the accepted readiness loader once with the campaign id and preserves existing detail loading", async () => {
    await renderPage();

    expect(mocks.loadCampaignDetailPageData).toHaveBeenCalledTimes(1);
    expect(mocks.loadCampaignDetailPageData).toHaveBeenCalledWith(campaignId);
    expect(mocks.loadCampaignProductionReadiness).toHaveBeenCalledTimes(1);
    expect(mocks.loadCampaignProductionReadiness).toHaveBeenCalledWith(campaignId);
  });

  it("renders a fully ready production-readiness panel with safe counts", async () => {
    const html = await renderPage();

    for (const text of [
      "Production Readiness",
      "Campaign composition",
      "Artwork",
      "Financial requirements",
      "Overall readiness",
      "Configured slot count",
      "Actual slot count",
      "Eligible finalized Placements",
      "Artwork-ready Placements",
      "Financially ready Placements",
      "Ready for production",
      "Mock controlled campaign release",
    ]) {
      expect(html).toContain(text);
    }

    expect(mocks.releaseForm).toHaveBeenCalledWith({
      campaignId,
      campaignName: "Spring Mailer",
    });
  });

  it("renders composition blockers safely without deriving new detail", async () => {
    mocks.loadCampaignProductionReadiness.mockResolvedValueOnce(
      readiness({
        composition: { ready: false },
        overallReady: false,
        blocker: {
          code: "slot_count_mismatch",
          label: "Slot count mismatch",
          explanation: "The configured and actual production slot counts do not match.",
        },
      }),
    );

    const html = await renderPage();

    expect(html).toContain("Slot count mismatch");
    expect(html).toContain("The configured and actual production slot counts do not match.");
    expect(html).toContain("Not ready for production");
    expect(mocks.releaseForm).not.toHaveBeenCalled();
  });

  it("renders artwork blockers safely without exposing artwork evidence", async () => {
    mocks.loadCampaignProductionReadiness.mockResolvedValueOnce(
      readiness({
        artwork: { ready: false },
        overallReady: false,
        blocker: {
          code: "artwork_not_ready",
          label: "Artwork not ready",
          explanation: "One or more finalized Placements still need print-ready artwork.",
        },
      }),
    );

    const html = await renderPage();

    expect(html).toContain("Artwork not ready");
    expect(html).toContain("One or more finalized Placements still need print-ready artwork.");
    expect(html).not.toContain("storage_object_path");
    expect(html).not.toContain("filename");
  });

  it("renders coarse financial readiness safely", async () => {
    mocks.loadCampaignProductionReadiness.mockResolvedValueOnce(
      readiness({
        financial: { ready: false },
        overallReady: false,
        counts: {
          configuredSlots: 2,
          actualSlots: 2,
          eligiblePlacements: 1,
          artworkReadyPlacements: 1,
          financiallyReadyPlacements: 0,
        },
        blocker: {
          code: "financial_not_ready",
          label: "Financial requirements not ready",
          explanation: "Financial requirements are not ready for production.",
        },
      }),
    );

    const html = await renderPage();

    expect(html).toContain("Financial requirements not ready");
    expect(html).toContain("Financially ready Placements");
    expect(html).toContain(">0<");
    expect(html).not.toContain("amount due");
    expect(html).not.toContain("receipt");
  });

  it("renders a precise financial blocker when the authorized model supplies it", async () => {
    mocks.loadCampaignProductionReadiness.mockResolvedValueOnce(
      readiness({
        financial: { ready: false },
        overallReady: false,
        blocker: {
          code: "financial_unsatisfied",
          label: "Payment requirement not satisfied",
          explanation: "One or more payment requirements are not yet satisfied.",
        },
      }),
    );

    const html = await renderPage();

    expect(html).toContain("Payment requirement not satisfied");
    expect(html).toContain("One or more payment requirements are not yet satisfied.");
    expect(html).not.toContain("USD 100.00");
  });

  it("shows safe historical release timing even after the campaign advances later", async () => {
    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
      detailData({
        campaign: {
          ...detailData().campaign,
          status: "sent_to_printer",
        },
      }),
    );
    mocks.loadCampaignProductionReadiness.mockResolvedValueOnce(
      readiness({
        campaignStatus: "sent_to_printer",
        overallReady: false,
        released: {
          present: true,
          releasedAt: "2026-08-06T17:45:00.000Z",
          releasedAtDisplay: releaseTimestamp,
        },
      }),
    );

    const html = await renderPage();

    expect(html).toContain(`Production released: ${releaseTimestamp}`);
    expect(html).toContain("sent to printer");
    expect(mocks.releaseForm).not.toHaveBeenCalled();
  });

  it.each([
    ["owner", true],
    ["administrator", true],
    ["designer", true],
    ["finance", false],
    ["sales_manager", false],
    ["salesperson", false],
    ["advertiser", false],
  ] as const)("shows the controlled release form only for %s when proofing, ready, and unreleased", async (membershipRole, visible) => {
    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(detailData({ membershipRole }));

    await renderPage();

    expect(mocks.releaseForm).toHaveBeenCalledTimes(visible ? 1 : 0);
  });

  it.each([
    ["proofing but not ready", detailData(), readiness({ overallReady: false, blocker: { code: "slot_not_ready", label: "Slots not ready", explanation: "One or more production slots are not finalized." } }), false],
    ["ready but blocked", detailData(), readiness({ blocker: { code: "financial_not_ready", label: "Financial requirements not ready", explanation: "Financial requirements are not ready for production." } }), false],
    ["already released", detailData(), readiness({ released: { present: true, releasedAt: "2026-08-06T17:45:00.000Z", releasedAtDisplay: releaseTimestamp } }), false],
    ["ready_for_print", detailData({ campaign: { ...detailData().campaign, status: "ready_for_print" } }), readiness({ campaignStatus: "ready_for_print" }), false],
    ["sent_to_printer", detailData({ campaign: { ...detailData().campaign, status: "sent_to_printer" } }), readiness({ campaignStatus: "sent_to_printer" }), false],
    ["mailed_or_published", detailData({ campaign: { ...detailData().campaign, status: "mailed_or_published" } }), readiness({ campaignStatus: "mailed_or_published" }), false],
    ["completed", detailData({ campaign: { ...detailData().campaign, status: "completed" } }), readiness({ campaignStatus: "completed" }), false],
    ["canceled", detailData({ campaign: { ...detailData().campaign, status: "canceled" } }), readiness({ campaignStatus: "canceled" }), false],
  ] as const)("hides the controlled release form for %s", async (_label, pageData, readinessModel, visible) => {
    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(pageData);
    mocks.loadCampaignProductionReadiness.mockResolvedValueOnce(readinessModel);

    await renderPage();

    expect(mocks.releaseForm).toHaveBeenCalledTimes(visible ? 1 : 0);
  });

  it("removes only the generic proofing to ready-for-print transition", async () => {
    const html = await renderPage();

    expect(html).toContain("Generic transitions: ");
    expect(html).not.toContain("ready_for_print");
  });

  it("removes printer submission while preserving unprotected generic transitions", async () => {
    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
      detailData({
        campaign: {
          ...detailData().campaign,
          status: "artwork_collection",
        },
      }),
    );
    let html = await renderPage();
    expect(html).toContain("Generic transitions: proofing");

    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
      detailData({
        campaign: {
          ...detailData().campaign,
          status: "ready_for_print",
        },
      }),
    );
    html = await renderPage();
    expect(html).toContain("Generic transitions: ");
    expect(html).not.toContain("sent_to_printer");

    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
      detailData({
        campaign: {
          ...detailData().campaign,
          status: "sent_to_printer",
        },
      }),
    );
    html = await renderPage();
    expect(html).toContain("Generic transitions: mailed_or_published");

    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
      detailData({
        campaign: {
          ...detailData().campaign,
          status: "mailed_or_published",
        },
      }),
    );
    html = await renderPage();
    expect(html).toContain("Generic transitions: completed");

    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
      detailData({
        campaign: {
          ...detailData().campaign,
          status: "draft",
        },
      }),
    );
    html = await renderPage();
    expect(html).toContain("Generic transitions: selling");
  });

  it("does not expose sensitive readiness-only identifiers or role detail in rendered text", async () => {
    const html = await renderPage();

    for (const text of [
      "production_release_id",
      "operation_id",
      "membership_id",
      "organization_id",
      "role",
      "receipt_id",
      "waiver",
      "reversal",
      "storage_bucket",
      "storage_object_path",
      "53000000-0000-4000-8000-000000000001",
    ]) {
      expect(html).not.toContain(text);
    }
  });
});

import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

import { CampaignProductionPackageQueryError } from "@/lib/query";
import type { CampaignProductionReadinessViewModel } from "@/lib/view-models/campaign-production-readiness";
import type { CampaignProductionPackageViewModel } from "@/lib/view-models/campaign-production-package";
import type { CampaignProductionCloseoutViewModel } from "@/lib/view-models/campaign-production-closeout";

import type { CampaignDetailPageData } from "./data";

const mocks = vi.hoisted(() => ({
  loadCampaignDetailPageData: vi.fn(),
  loadCampaignProductionReadiness: vi.fn(),
  loadCampaignProductionPackage: vi.fn(),
  loadCampaignProductionCloseout: vi.fn(),
  recordFulfillmentForm: vi.fn(),
  completeCloseoutForm: vi.fn(),
  releaseForm: vi.fn(),
  createPackageForm: vi.fn(),
  submitPrinterForm: vi.fn(),
  statusControl: vi.fn(),
  campaignCancellationControl: vi.fn(),
  cancellationControl: vi.fn(),
  reserveForm: vi.fn(),
  confirmSaleForm: vi.fn(),
}));

vi.mock("@/components/application-shell/direct-mail-boundary", () => ({
  requireDirectMailAccess: vi.fn().mockResolvedValue(undefined),
}));

vi.mock("./data", () => ({
  loadCampaignDetailPageData: mocks.loadCampaignDetailPageData,
}));
vi.mock("@/lib/query", () => ({
  loadCampaignProductionReadiness: mocks.loadCampaignProductionReadiness,
  loadCampaignProductionPackage: mocks.loadCampaignProductionPackage,
  loadCampaignProductionCloseout: mocks.loadCampaignProductionCloseout,
  CampaignProductionPackageQueryError: class CampaignProductionPackageQueryError extends Error {
    constructor(public readonly code: string) {
      super(code);
    }
  },
  CampaignProductionCloseoutQueryError: class CampaignProductionCloseoutQueryError extends Error {},
}));
vi.mock("@/components/campaigns/release-campaign-to-ready-for-print-form", () => ({
  ReleaseCampaignToReadyForPrintForm: (props: unknown) => {
    mocks.releaseForm(props);
    return <div>Mock controlled campaign release</div>;
  },
}));
vi.mock("@/components/campaigns/create-production-package-form", () => ({
  CreateProductionPackageForm: (props: unknown) => {
    mocks.createPackageForm(props);
    return <div>Mock create production package form</div>;
  },
}));
vi.mock("@/components/campaigns/submit-campaign-to-printer-form", () => ({
  SubmitCampaignToPrinterForm: (props: unknown) => {
    mocks.submitPrinterForm(props);
    return <div>Mock submit campaign to printer form</div>;
  },
}));
vi.mock("@/components/campaigns/record-campaign-fulfillment-form", () => ({
  RecordCampaignFulfillmentForm: (props: unknown) => {
    mocks.recordFulfillmentForm(props);
    return <div>Mock record fulfillment form</div>;
  },
}));
vi.mock("@/components/campaigns/complete-campaign-closeout-form", () => ({
  CompleteCampaignCloseoutForm: (props: unknown) => {
    mocks.completeCloseoutForm(props);
    return <div>Mock complete closeout form</div>;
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
vi.mock("@/components/campaigns/confirm-sale-form", () => ({
  ConfirmSaleForm: (props: unknown) => {
    mocks.confirmSaleForm(props);
    return <div>Confirm Sale control</div>;
  },
}));

import CampaignDetail from "./page";

const campaignId = "11111111-1111-4111-8111-111111111111";
const releaseTimestamp = "Aug 6, 2026, 5:45 PM UTC";
const manifestSchema = "atlas.production-manifest.v1" as const;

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
        id: "21111111-1111-4111-8111-111111111111",
        identifier: "A-01",
        side_or_section: "Front",
        status: "sold",
        standard_price_cents: 25000,
      },
      {
        id: "21111111-1111-4111-8111-111111111112",
        identifier: "A-02",
        side_or_section: "Back",
        status: "available",
        standard_price_cents: 25000,
      },
    ],
    advertisers: [{ id: "31111111-1111-4111-8111-111111111111", name: "Atlas Dental" }],
    placements: [
      {
        id: "41111111-1111-4111-8111-111111111111",
        campaign_slot_id: "21111111-1111-4111-8111-111111111111",
        sale_price_cents: 25000,
        status: "confirmed",
        artwork_status: "print_ready",
        advertisers: { name: "Atlas Dental" },
        opportunities: { stage: "closed_won" },
        confirmation_state: "confirmed",
      },
    ],
    reservationOpportunities: [],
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

function packageModel(
  overrides: Partial<CampaignProductionPackageViewModel> = {},
): CampaignProductionPackageViewModel {
  const campaignStatus = overrides.campaignStatus ?? "ready_for_print";
  return {
    campaignId,
    campaignStatus,
    package: {
      present: true,
      createdAt: "2026-08-07T12:34:56.789Z",
      createdAtDisplay: "Aug 7, 2026, 12:34 PM UTC",
      manifestVersion: manifestSchema,
      assetCount: 2,
      totalAssetBytes: "1234567",
      integrityVerified: true,
      manifest: {
        campaign: {
          name: "Spring Mailer",
          territory: "Ohio",
          product_type: "mailer",
          publication_date: "2026-09-01",
          print_deadline: "2026-08-20",
          mailing_quantity: 1000,
          slot_count: 1,
        },
        production: {
          finished_width: "6.25",
          finished_height: "9",
          dimension_unit: "in",
          bleed: "0.125",
          safe_margin: "0.25",
          printed_sides: 2,
          color_mode: "CMYK",
          minimum_resolution_dpi: 300,
          stock_substrate: "100 lb gloss cover",
          finish_coating: "Aqueous",
          output_profile: null,
          preferred_print_method: null,
          proof_type: null,
          quantity_tolerance_percent: null,
          notes: null,
        },
        release: {
          released_at: "2026-08-07T12:34:56.789Z",
        },
        slots: [
          {
            sequence: 2,
            label: "A-01",
            section: "Front",
            advertiser_name: "Atlas Dental",
            artwork: [
              {
                sequence: 3,
                role: "print_front",
                path: "private/bucket/storage_object_path/99999999-9999-4999-8999-999999999999",
                media_type: "application/pdf",
                bytes: 345678,
              },
              {
                sequence: 4,
                role: "proof",
                path: "trusted/provider/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
                media_type: "image/png",
                bytes: 456789,
              },
            ],
          },
          {
            sequence: 1,
            label: "B-02",
            section: "Back",
            advertiser_name: "Atlas Roofing",
            artwork: [
              {
                sequence: 1,
                role: "print_back",
                path: "never/render/me",
                media_type: "application/pdf",
                bytes: 111111,
              },
            ],
          },
        ],
      },
    },
    submission: {
      present: campaignStatus !== "ready_for_print",
      submittedAt: campaignStatus === "ready_for_print" ? null : "2026-08-07T13:00:00.000Z",
      submittedAtDisplay: campaignStatus === "ready_for_print" ? null : "Aug 7, 2026, 1:00 PM UTC",
      method: campaignStatus === "ready_for_print" ? null : "printer_portal",
      printerName: campaignStatus === "ready_for_print" ? null : "Atlas Print",
      externalReference: campaignStatus === "ready_for_print" ? null : "JOB-42",
      submittedByDisplayName: campaignStatus === "ready_for_print" ? null : "Morgan Lee",
    },
    ...overrides,
  };
}

function closeoutModel(
  overrides: Partial<CampaignProductionCloseoutViewModel> = {},
): CampaignProductionCloseoutViewModel {
  return {
    campaignId,
    campaignStatus: "sent_to_printer",
    packageIntegrityVerified: true,
    submissionPresent: true,
    placementCounts: { confirmed: 1, completed: 0 },
    fulfillment: {
      present: false, kind: null, occurredAt: null, occurredAtDisplay: null,
      actualQuantity: null, confirmationSource: null, evidenceReference: null,
      discrepancyNote: null, recordedByDisplayName: null,
    },
    completion: {
      present: false, completedAt: null, completedAtDisplay: null,
      completedByDisplayName: null,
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
  vi.resetAllMocks();
  mocks.loadCampaignDetailPageData.mockResolvedValue(detailData());
  mocks.loadCampaignProductionReadiness.mockResolvedValue(readiness());
  mocks.loadCampaignProductionPackage.mockResolvedValue(packageModel());
  mocks.loadCampaignProductionCloseout.mockResolvedValue(closeoutModel());
});

describe("campaign detail page", () => {
  it("calls the accepted readiness loader once with the campaign id and preserves existing detail loading", async () => {
    await renderPage();

    expect(mocks.loadCampaignDetailPageData).toHaveBeenCalledTimes(1);
    expect(mocks.loadCampaignDetailPageData).toHaveBeenCalledWith(campaignId);
    expect(mocks.loadCampaignProductionReadiness).toHaveBeenCalledTimes(1);
    expect(mocks.loadCampaignProductionReadiness).toHaveBeenCalledWith(campaignId);
  });

  it("passes focused opaque renewal context to assigned Salesperson reservation controls", async () => {
    const opportunityKey = `cc1_${"a".repeat(64)}`;
    const reservationOpportunity = {
      opportunityKey,
      advertiserRef: `cc1_${"b".repeat(64)}`,
      advertiserName: "Atlas Dental",
      stage: "renewal_due",
      assignedOwnerName: "Assigned Salesperson",
      sourceCampaignName: "Prior Campaign",
      isRenewal: true,
    };
    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(detailData({
      campaign: { ...detailData().campaign, status: "selling" },
      membershipRole: "salesperson",
      reservationOpportunities: [reservationOpportunity],
    }));

    renderToStaticMarkup(await CampaignDetail({
      params: Promise.resolve({ campaignId }),
      searchParams: Promise.resolve({ renewal: opportunityKey }),
    }));

    expect(mocks.reserveForm).toHaveBeenCalledTimes(1);
    expect(mocks.reserveForm).toHaveBeenCalledWith(expect.objectContaining({
      campaignId,
      focusedOpportunityKey: opportunityKey,
      opportunities: [reservationOpportunity],
    }));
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

  it("renders no campaign, slot, placement, or derived financial values for Designer-safe data", async () => {
    const safe = detailData({ membershipRole: "designer" });
    mocks.loadCampaignDetailPageData.mockResolvedValueOnce({
      ...safe,
      campaign: {
        ...safe.campaign,
        standard_slot_price_cents: null,
        estimated_printing_cost_cents: null,
        estimated_postage_cost_cents: null,
      },
      slots: safe.slots.map((slot) => ({ ...slot, standard_price_cents: null })),
      placements: safe.placements.map((placement) => ({
        ...placement,
        sale_price_cents: null,
        confirmation_state: null,
      })),
    });

    const html = await renderPage();

    for (const label of [
      "Standard slot price", "Printing cost", "Postage cost",
      "Estimated gross revenue", "Reserved revenue",
      "Remaining inventory value", "Gross margin estimate", "Sale price",
    ]) expect(html).not.toContain(label);
    expect(html).not.toContain("$250.00");
    expect(mocks.confirmSaleForm).not.toHaveBeenCalled();
  });

  it("shows Confirm Sale only for an eligible reserved placement", async () => {
    const page = detailData();
    mocks.loadCampaignDetailPageData.mockResolvedValueOnce({
      ...page,
      campaign: { ...page.campaign, status: "selling" },
      slots: [{ ...page.slots[0], status: "reserved" }],
      placements: [{
        ...page.placements[0],
        status: "reserved",
        opportunities: { stage: "reserved" },
        confirmation_state: "eligible",
      }],
    });

    const html = await renderPage();

    expect(html).toContain("Confirm Sale control");
    expect(mocks.confirmSaleForm).toHaveBeenCalledWith({
      placementId: "41111111-1111-4111-8111-111111111111",
      advertiserName: "Atlas Dental",
      slotIdentifier: "A-01",
    });
  });

  it("explains payment gating and renders the confirmed Sold/Won business result", async () => {
    const page = detailData();
    mocks.loadCampaignDetailPageData.mockResolvedValueOnce({
      ...page,
      campaign: { ...page.campaign, status: "selling" },
      slots: [{ ...page.slots[0], status: "reserved" }],
      placements: [{
        ...page.placements[0],
        status: "reserved",
        opportunities: { stage: "reserved" },
        confirmation_state: "payment_required",
      }],
    });
    let html = await renderPage();
    expect(html).toContain("Confirm Sale becomes available after the full payment requirement is satisfied.");
    expect(html).toContain("Manage payment");
    expect(mocks.confirmSaleForm).not.toHaveBeenCalled();

    mocks.loadCampaignDetailPageData.mockResolvedValueOnce({
      ...page,
      placements: [{
        ...page.placements[0],
        opportunities: { stage: "won" },
        confirmation_state: "confirmed",
      }],
    });
    html = await renderPage();
    expect(html).toContain("Sale confirmed.");
    expect(html).toContain("Atlas Dental owns A-01.");
    expect(html).toContain("Placement Confirmed");
    expect(html).toContain("Slot Sold");
    expect(html).toContain("Opportunity Won");
    expect(html).toContain("obtain or complete artwork");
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

  it("shows the release form only for proofing ready campaigns and authorized roles", async () => {
    await renderPage();

    expect(mocks.releaseForm).toHaveBeenCalledWith({
      campaignId,
      campaignName: "Spring Mailer",
    });
  });

  it.each([
    ["finance"],
    ["sales_manager"],
    ["salesperson"],
    ["advertiser"],
  ] as const)("does not load or render production package controls for unauthorized role %s", async (membershipRole) => {
    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
      detailData({
        membershipRole,
        campaign: {
          ...detailData().campaign,
          status: "ready_for_print",
        },
      }),
    );
    mocks.loadCampaignProductionReadiness.mockResolvedValueOnce(
      readiness({ campaignStatus: "ready_for_print" }),
    );

    const html = await renderPage();

    expect(mocks.loadCampaignProductionPackage).not.toHaveBeenCalled();
    expect(mocks.createPackageForm).not.toHaveBeenCalled();
    expect(mocks.submitPrinterForm).not.toHaveBeenCalled();
    expect(html).not.toContain("Download production manifest");
    expect(html).not.toContain("/production-package/assets/");
    expect(html).toContain("Generic transitions: ");
    expect(html).toContain("Campaign slots");
  });

  it("keeps the campaign page available to Salespeople without calling the restricted readiness read", async () => {
    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
      detailData({ membershipRole: "salesperson" }),
    );

    const html = await renderPage();

    expect(mocks.loadCampaignProductionReadiness).not.toHaveBeenCalled();
    expect(mocks.loadCampaignProductionPackage).not.toHaveBeenCalled();
    expect(html).toContain("Spring Mailer");
    expect(html).toContain("Campaign slots");
    expect(html).not.toContain("Production Readiness");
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

  it("does not show package creation before ready_for_print", async () => {
    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
      detailData({ campaign: { ...detailData().campaign, status: "proofing" } }),
    );

    const html = await renderPage();

    expect(html).toContain("Production package will be available when this campaign reaches ready for print.");
    expect(mocks.createPackageForm).not.toHaveBeenCalled();
    expect(mocks.submitPrinterForm).not.toHaveBeenCalled();
    expect(mocks.loadCampaignProductionPackage).not.toHaveBeenCalled();
  });

  it("shows package creation form only for ready_for_print when package is absent", async () => {
    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
      detailData({ campaign: { ...detailData().campaign, status: "ready_for_print" } }),
    );
    mocks.loadCampaignProductionReadiness.mockResolvedValueOnce(
      readiness({ campaignStatus: "ready_for_print" }),
    );
    mocks.loadCampaignProductionPackage.mockResolvedValueOnce(
      packageModel({
        campaignStatus: "ready_for_print",
        package: {
          ...packageModel().package,
          present: false,
          createdAt: null,
          createdAtDisplay: null,
          manifestVersion: null,
          assetCount: null,
          totalAssetBytes: null,
          manifest: null,
          integrityVerified: null,
        },
      }),
    );

    const html = await renderPage();

    expect(mocks.loadCampaignProductionPackage).toHaveBeenCalledTimes(1);
    expect(mocks.loadCampaignProductionPackage).toHaveBeenCalledWith(campaignId);
    expect(html).toContain("Production package not created");
    expect(mocks.createPackageForm).toHaveBeenCalledWith({
      campaignId,
      canCreate: true,
    });
    expect(mocks.submitPrinterForm).not.toHaveBeenCalled();
    expect(html).not.toContain("Download production manifest");
    expect(html).not.toContain("/production-package/assets/");
  });

  it("shows package summary, manifest, assets, and printer submission form for ready_for_print package", async () => {
    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
      detailData({ campaign: { ...detailData().campaign, status: "ready_for_print" } }),
    );
    mocks.loadCampaignProductionReadiness.mockResolvedValueOnce(
      readiness({ campaignStatus: "ready_for_print" }),
    );

    const html = await renderPage();

    expect(html).toContain("Package summary");
    expect(html).toContain("Manufacturing specifications");
    expect(html).toContain("6.25 x 9 in");
    expect(html).toContain("CMYK, 300 DPI");
    expect(html).toContain("100 lb gloss cover; Aqueous");
    expect(html).toContain("Aug 7, 2026, 12:34 PM UTC");
    expect(html).toContain("1,234,567 bytes");
    expect(html).toContain("Download production manifest");
    expect(html).toContain(
      `href="/campaigns/${campaignId}/production-package/manifest"`,
    );

    expect(html).toContain("Slot 2: A-01");
    expect(html).toContain("Section: Front | Advertiser: Atlas Dental");
    expect(html).toContain(
      `href="/campaigns/${campaignId}/production-package/assets/2/3"`,
    );
    expect(html).toContain(
      `href="/campaigns/${campaignId}/production-package/assets/2/4"`,
    );
    expect(html).toContain(
      `href="/campaigns/${campaignId}/production-package/assets/1/1"`,
    );

    expect(html).not.toContain("private/bucket");
    expect(html).not.toContain("storage_object_path");
    expect(html).not.toContain("99999999-9999-4999-8999-999999999999");
    expect(html).not.toContain("aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa");
    expect(html).not.toContain("releaseId");
    expect(html).not.toContain("operationId");
    expect(html).not.toContain("sourceAssetId");
    expect(html).not.toContain("digest");
    expect(html).not.toContain("productionPackageId");

    expect(mocks.submitPrinterForm).toHaveBeenCalledWith({
      campaignId,
      canSubmit: true,
    });
    expect(mocks.createPackageForm).not.toHaveBeenCalled();
  });

  it("shows downloads but no forms and submitted state when campaign is sent_to_printer", async () => {
    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
      detailData({ campaign: { ...detailData().campaign, status: "sent_to_printer" } }),
    );
    mocks.loadCampaignProductionReadiness.mockResolvedValueOnce(
      readiness({ campaignStatus: "sent_to_printer", released: { present: true, releasedAt: "2026-08-06T17:45:00.000Z", releasedAtDisplay: releaseTimestamp } }),
    );
    mocks.loadCampaignProductionPackage.mockResolvedValueOnce(
      packageModel({ campaignStatus: "sent_to_printer" }),
    );

    const html = await renderPage();

    expect(html).toContain("Submitted to printer");
    expect(html).toContain("Printer submission recorded");
    expect(html).toContain("Atlas Print");
    expect(html).toContain("printer portal");
    expect(html).toContain("Aug 7, 2026, 1:00 PM UTC");
    expect(html).toContain("Morgan Lee");
    expect(html).toContain("JOB-42");
    expect(html).toContain("Download production manifest");
    expect(mocks.createPackageForm).not.toHaveBeenCalled();
    expect(mocks.submitPrinterForm).not.toHaveBeenCalled();
  });

  it("blocks package downloads and printer submission when integrity is stale", async () => {
    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
      detailData({ campaign: { ...detailData().campaign, status: "ready_for_print" } }),
    );
    mocks.loadCampaignProductionReadiness.mockResolvedValueOnce(
      readiness({ campaignStatus: "ready_for_print" }),
    );
    const current = packageModel();
    mocks.loadCampaignProductionPackage.mockResolvedValueOnce(
      packageModel({
        package: { ...current.package, integrityVerified: false },
      }),
    );

    const html = await renderPage();

    expect(html).toContain("Integrity blocked");
    expect(html).toContain("no longer matches its authoritative Artwork or Storage evidence");
    expect(html).not.toContain("Download production manifest");
    expect(html).not.toContain("/production-package/assets/");
    expect(mocks.submitPrinterForm).not.toHaveBeenCalled();
    expect(mocks.createPackageForm).not.toHaveBeenCalled();
  });

  it("fails closed when campaign, readiness, and package statuses do not reconcile", async () => {
    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
      detailData({ campaign: { ...detailData().campaign, status: "ready_for_print" } }),
    );
    mocks.loadCampaignProductionReadiness.mockResolvedValueOnce(
      readiness({ campaignStatus: "ready_for_print" }),
    );
    mocks.loadCampaignProductionPackage.mockResolvedValueOnce(
      packageModel({ campaignStatus: "sent_to_printer" }),
    );

    const html = await renderPage();

    expect(html).toContain("Production state changed while this page was loading");
    expect(html).toContain("Production package state changed while this page was loading");
    expect(html).not.toContain("Download production manifest");
    expect(mocks.submitPrinterForm).not.toHaveBeenCalled();
    expect(mocks.createPackageForm).not.toHaveBeenCalled();
  });

  it.each([
    ["mailed_or_published", "Campaign is mailed or published"],
    ["completed", "Campaign is completed"],
  ] as const)("shows package downloads and no forms for %s", async (status, stateText) => {
    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
      detailData({ campaign: { ...detailData().campaign, status } }),
    );
    mocks.loadCampaignProductionReadiness.mockResolvedValueOnce(
      readiness({ campaignStatus: status, released: { present: true, releasedAt: "2026-08-06T17:45:00.000Z", releasedAtDisplay: releaseTimestamp } }),
    );
    mocks.loadCampaignProductionPackage.mockResolvedValueOnce(
      packageModel({ campaignStatus: status }),
    );

    const html = await renderPage();

    expect(html).toContain("Download production manifest");
    expect(html).toContain(stateText);
    expect(mocks.createPackageForm).not.toHaveBeenCalled();
    expect(mocks.submitPrinterForm).not.toHaveBeenCalled();
  });

  it("for canceled campaigns shows coarse package unavailability and hides active download/submission controls", async () => {
    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
      detailData({ campaign: { ...detailData().campaign, status: "canceled" } }),
    );
    mocks.loadCampaignProductionReadiness.mockResolvedValueOnce(
      readiness({ campaignStatus: "canceled" }),
    );

    const html = await renderPage();

    expect(mocks.loadCampaignProductionPackage).not.toHaveBeenCalled();
    expect(html).toContain("Production package downloads are unavailable for canceled campaigns.");
    expect(html).not.toContain("Download production manifest");
    expect(html).not.toContain("/production-package/assets/");
    expect(mocks.createPackageForm).not.toHaveBeenCalled();
    expect(mocks.submitPrinterForm).not.toHaveBeenCalled();
  });

  it("removes only the generic proofing to ready-for-print transition", async () => {
    const html = await renderPage();

    expect(html).toContain("Generic transitions: ");
    expect(html).not.toContain("ready_for_print");
  });

  it("reserves every evidence-protected production edge while preserving earlier generic transitions", async () => {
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
    expect(html).toContain("Generic transitions: ");
    expect(html).not.toContain("Generic transitions: mailed_or_published");

    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
      detailData({
        campaign: {
          ...detailData().campaign,
          status: "mailed_or_published",
        },
      }),
    );
    html = await renderPage();
    expect(html).toContain("Generic transitions: ");
    expect(html).not.toContain("Generic transitions: completed");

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

  it("keeps generic ready_for_print to sent_to_printer transition absent", async () => {
    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
      detailData({ campaign: { ...detailData().campaign, status: "ready_for_print" } }),
    );
    mocks.loadCampaignProductionReadiness.mockResolvedValueOnce(
      readiness({ campaignStatus: "ready_for_print" }),
    );

    const html = await renderPage();

    expect(html).toContain("Generic transitions: ");
    expect(html).not.toContain("sent_to_printer");
  });

  it("passes only campaign id and boolean capability props to client production forms", async () => {
    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
      detailData({ campaign: { ...detailData().campaign, status: "ready_for_print" } }),
    );
    mocks.loadCampaignProductionReadiness.mockResolvedValueOnce(
      readiness({ campaignStatus: "ready_for_print" }),
    );

    await renderPage();

    expect(mocks.submitPrinterForm).toHaveBeenCalledWith({
      campaignId,
      canSubmit: true,
    });

    const submittedProps = JSON.stringify(mocks.submitPrinterForm.mock.calls[0][0]);
    expect(submittedProps).not.toContain("role");
    expect(submittedProps).not.toContain("organization");
    expect(submittedProps).not.toContain("release");
    expect(submittedProps).not.toContain("package");
  });

  it("loads production package at most once and only for authorized statuses", async () => {
    for (const status of ["ready_for_print", "sent_to_printer", "mailed_or_published", "completed"] as const) {
      vi.clearAllMocks();
      mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
        detailData({ campaign: { ...detailData().campaign, status }, membershipRole: "owner" }),
      );
      mocks.loadCampaignProductionReadiness.mockResolvedValueOnce(
        readiness({ campaignStatus: status }),
      );
      mocks.loadCampaignProductionPackage.mockResolvedValueOnce(
        packageModel({ campaignStatus: status }),
      );

      await renderPage();

      expect(mocks.loadCampaignProductionPackage).toHaveBeenCalledTimes(1);
      expect(mocks.loadCampaignProductionPackage).toHaveBeenCalledWith(campaignId);
    }
  });

  it.each(["draft", "selling", "artwork_collection", "proofing", "canceled"] as const)(
    "does not load production package for status %s",
    async (status) => {
      mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
        detailData({ campaign: { ...detailData().campaign, status }, membershipRole: "owner" }),
      );
      mocks.loadCampaignProductionReadiness.mockResolvedValueOnce(
        readiness({ campaignStatus: status }),
      );

      await renderPage();

      expect(mocks.loadCampaignProductionPackage).not.toHaveBeenCalled();
    },
  );

  it.each(["finance", "sales_manager", "salesperson", "advertiser"] as const)(
    "does not load production package for unauthorized membership role %s",
    async (membershipRole) => {
      mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
        detailData({
          membershipRole,
          campaign: {
            ...detailData().campaign,
            status: "ready_for_print",
          },
        }),
      );
      mocks.loadCampaignProductionReadiness.mockResolvedValueOnce(
        readiness({ campaignStatus: "ready_for_print" }),
      );

      const html = await renderPage();

      expect(mocks.loadCampaignProductionPackage).not.toHaveBeenCalled();
      expect(html).toContain("Campaign slots");
      expect(html).toContain("Generic transitions: ");
    },
  );

  it("keeps existing generic transitions while keeping ready_for_print to sent_to_printer non-generic", async () => {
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
    expect(html).toContain("Generic transitions: ");
    expect(html).not.toContain("Generic transitions: mailed_or_published");

    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
      detailData({
        campaign: {
          ...detailData().campaign,
          status: "mailed_or_published",
        },
      }),
    );
    html = await renderPage();
    expect(html).toContain("Generic transitions: ");
    expect(html).not.toContain("Generic transitions: completed");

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
      "41111111-1111-4111-8111-111111111111",
      "99999999-9999-4999-8999-999999999999",
    ]) {
      expect(html).not.toContain(text);
    }
  });

  it("fails closed on package query authorization errors without breaking core campaign page", async () => {
    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
      detailData({ campaign: { ...detailData().campaign, status: "ready_for_print" } }),
    );
    mocks.loadCampaignProductionReadiness.mockResolvedValueOnce(
      readiness({ campaignStatus: "ready_for_print" }),
    );
    mocks.loadCampaignProductionPackage.mockRejectedValueOnce(
      new CampaignProductionPackageQueryError("CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED"),
    );

    const html = await renderPage();

    expect(mocks.loadCampaignProductionPackage).toHaveBeenCalledTimes(1);
    expect(html).toContain("Campaign slots");
    expect(html).not.toContain("Download production manifest");
    expect(mocks.createPackageForm).not.toHaveBeenCalled();
    expect(html).toContain("Production package state could not be verified safely.");
  });

  it("renders fulfillment controls only from verified sent-to-printer closeout state", async () => {
    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
      detailData({ campaign: { ...detailData().campaign, status: "sent_to_printer" } }),
    );
    mocks.loadCampaignProductionReadiness.mockResolvedValueOnce(readiness({ campaignStatus: "sent_to_printer" }));
    mocks.loadCampaignProductionPackage.mockResolvedValueOnce(packageModel({ campaignStatus: "sent_to_printer" }));
    const html = await renderPage();
    expect(html).toContain("Production Closeout");
    expect(html).toContain("Mock record fulfillment form");
    expect(mocks.recordFulfillmentForm).toHaveBeenCalledWith(expect.objectContaining({ campaignId }));
    expect(mocks.statusControl).toHaveBeenCalledWith(expect.objectContaining({ next: [] }));
  });

  it("shows immutable fulfillment evidence and the dedicated completion control", async () => {
    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
      detailData({ campaign: { ...detailData().campaign, status: "mailed_or_published" } }),
    );
    mocks.loadCampaignProductionReadiness.mockResolvedValueOnce(readiness({ campaignStatus: "mailed_or_published" }));
    mocks.loadCampaignProductionPackage.mockResolvedValueOnce(packageModel({ campaignStatus: "mailed_or_published" }));
    mocks.loadCampaignProductionCloseout.mockResolvedValueOnce(closeoutModel({
      campaignStatus: "mailed_or_published",
      fulfillment: {
        present: true, kind: "mailed", occurredAt: "2026-09-01T15:00:00.000Z",
        occurredAtDisplay: "Sep 1, 2026, 3:00 PM UTC", actualQuantity: 995,
        confirmationSource: "Mail-house manifest", evidenceReference: "DROP-42",
        discrepancyNote: "Five pieces removed after quality review.", recordedByDisplayName: "Morgan Lee",
      },
    }));
    const html = await renderPage();
    expect(html).toContain("Mail-house manifest");
    expect(html).toContain("DROP-42");
    expect(html).toContain("Mock complete closeout form");
    expect(mocks.completeCloseoutForm).toHaveBeenCalledWith({ campaignId, confirmedPlacementCount: 1 });
  });

  it("fails closed on stale production evidence and exposes no closeout mutation", async () => {
    mocks.loadCampaignDetailPageData.mockResolvedValueOnce(
      detailData({ campaign: { ...detailData().campaign, status: "sent_to_printer" } }),
    );
    mocks.loadCampaignProductionReadiness.mockResolvedValueOnce(readiness({ campaignStatus: "sent_to_printer" }));
    mocks.loadCampaignProductionPackage.mockResolvedValueOnce(packageModel({ campaignStatus: "sent_to_printer" }));
    mocks.loadCampaignProductionCloseout.mockResolvedValueOnce(closeoutModel({ packageIntegrityVerified: false }));
    const html = await renderPage();
    expect(html).toContain("Production evidence needs investigation");
    expect(html).toContain("do not rebuild or replace submitted history");
    expect(mocks.recordFulfillmentForm).not.toHaveBeenCalled();
    expect(mocks.completeCloseoutForm).not.toHaveBeenCalled();
  });
});

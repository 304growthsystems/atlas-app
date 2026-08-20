import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  context: vi.fn(),
  advertisers: vi.fn(),
  notFound: vi.fn(() => { throw new Error("not found"); }),
}));

vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/legacy-advertising-read-models", () => ({
  loadCampaignAdvertiserOptions: mocks.advertisers,
}));
vi.mock("next/navigation", () => ({ notFound: mocks.notFound }));

import { ApplicationQueryError } from "@/lib/query";
import { loadCampaignDetailPageData } from "./data";

const organizationId = "10000000-0000-4000-8000-000000000001";
const campaignId = "20000000-0000-4000-8000-000000000001";
const advertiserId = "30000000-0000-4000-8000-000000000001";
const opportunityKey = `cc1_${"a".repeat(64)}`;
const advertiserKey = `cc1_${"b".repeat(64)}`;

const detail = {
  campaign: {
    id: campaignId,
    name: "Selling Campaign",
    territory: "Ohio Valley",
    status: "selling",
    product_type: "Postcard",
    publication_date: "2027-09-10",
    mailing_quantity: 1000,
    configured_slot_count: 1,
    standard_slot_price_cents: 10000,
    estimated_printing_cost_cents: null,
    estimated_postage_cost_cents: null,
    category_exclusivity_enabled: true,
    sales_deadline: "2027-09-01",
    artwork_deadline: "2027-09-02",
    proof_deadline: "2027-09-03",
    print_deadline: "2027-09-04",
    currency: "USD",
  },
  slots: [{
    id: "40000000-0000-4000-8000-000000000001",
    identifier: "Slot 1",
    side_or_section: "Front",
    status: "available",
    standard_price_cents: 10000,
  }],
  placements: [],
};

const opportunity = {
  opportunity_key: opportunityKey,
  advertiser_key: advertiserKey,
  advertiser_name: "Renewal Dental",
  stage: "renewal_due",
  assigned_owner_name: "Assigned Salesperson",
  source_campaign_name: "Completed Campaign",
  is_renewal: true,
};

function arrange(
  opportunities: unknown = [opportunity],
  role = "salesperson",
  detailValue: unknown = detail,
) {
  const rpc = vi.fn((name: string) => Promise.resolve(name === "get_campaign_sale_detail"
    ? { data: detailValue, error: null }
    : { data: opportunities, error: null }));
  mocks.context.mockResolvedValue({
    supabase: { rpc },
    organizationId,
    membership: { role },
  });
  mocks.advertisers.mockResolvedValue([]);
  return rpc;
}

beforeEach(() => vi.clearAllMocks());

describe("campaign reservation Opportunity projection", () => {
  it("accepts an exact opaque row and supplies its safe advertiser to assigned Salespeople", async () => {
    const rpc = arrange();

    await expect(loadCampaignDetailPageData(campaignId)).resolves.toMatchObject({
      advertisers: [{ id: advertiserKey, name: "Renewal Dental" }],
      reservationOpportunities: [{
        opportunityKey,
        advertiserRef: advertiserKey,
        advertiserName: "Renewal Dental",
        stage: "renewal_due",
        assignedOwnerName: "Assigned Salesperson",
        sourceCampaignName: "Completed Campaign",
        isRenewal: true,
      }],
      membershipRole: "salesperson",
    });
    expect(rpc).toHaveBeenCalledWith("get_campaign_reservation_opportunities", {
      p_org_id: organizationId,
      p_campaign_id: campaignId,
    });
  });

  it.each([
    ["raw identifier", [{ ...opportunity, opportunity_key: advertiserId }]],
    ["raw advertiser identifier", [{ ...opportunity, advertiser_key: advertiserId }]],
    ["extra key", [{ ...opportunity, organization_id: organizationId }]],
    ["inconsistent renewal context", [{ ...opportunity, is_renewal: false }]],
    ["unsafe stage", [{ ...opportunity, stage: "reserved" }]],
    ["duplicate key", [opportunity, opportunity]],
    ["non-array", opportunity],
  ])("fails closed for %s", async (_label, rows) => {
    arrange(rows);

    await expect(loadCampaignDetailPageData(campaignId))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("rejects Campaign cost inputs returned to a Salesperson", async () => {
    arrange([opportunity], "salesperson", {
      ...detail,
      campaign: {
        ...detail.campaign,
        estimated_printing_cost_cents: 1000,
        estimated_postage_cost_cents: 2000,
      },
    });

    await expect(loadCampaignDetailPageData(campaignId))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });
});

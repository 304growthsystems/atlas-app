import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: vi.fn() }));

import { getCurrentContext } from "@/lib/auth";
import { loadRenewalPipeline, RenewalPipelineQueryError } from "./renewal-pipeline";

const mockedGetCurrentContext = vi.mocked(getCurrentContext);
const organizationId = "00000000-0000-4000-8000-000000000001";
const candidateKey = `ccn1_${"a".repeat(64)}`;
const opportunityKey = `cc1_${"b".repeat(64)}`;
const campaignKey = `ccn1_${"c".repeat(64)}`;
const candidate = {
  candidate_key: candidateKey,
  advertiser_name: "Atlas Dental",
  source_campaign_name: "Summer Guide",
  completed_at: "2026-08-19T14:00:00Z",
  suggested_owner_name: "Morgan Lee",
  queue_scope: "organization",
  has_outstanding_receivable: true,
  can_create: true,
};
const opportunity = {
  opportunity_key: opportunityKey,
  advertiser_name: "Acme Bakery",
  source_campaign_name: "Spring Guide",
  stage: "renewal_due",
  next_follow_up_on: "2026-08-25",
  assigned_owner_name: "Taylor Reed",
  campaign_key: null,
};

function arrange(
  candidates: unknown = [candidate],
  opportunities: unknown = [opportunity],
  role = "owner",
  failedRpc?: string,
) {
  const rpc = vi.fn(async (name: string) => ({
    data: name === "get_campaign_renewal_candidates" ? candidates : opportunities,
    error: name === failedRpc ? { message: "private database detail" } : null,
  }));
  mockedGetCurrentContext.mockResolvedValue({
    organizationId,
    membership: { role },
    supabase: { rpc },
  } as never);
  return rpc;
}

beforeEach(() => vi.clearAllMocks());

describe("renewal pipeline read model", () => {
  it("loads both authoritative RPCs and projects safe view models", async () => {
    const rpc = arrange();

    await expect(loadRenewalPipeline()).resolves.toEqual({
      candidates: [{
        candidateKey,
        advertiserName: "Atlas Dental",
        sourceCampaignName: "Summer Guide",
        completedAt: "2026-08-19T14:00:00.000Z",
        suggestedOwnerName: "Morgan Lee",
        queueScope: "organization",
        hasOutstandingReceivable: true,
      }],
      activeOpportunities: [{
        opportunityKey,
        advertiserName: "Acme Bakery",
        sourceCampaignName: "Spring Guide",
        stage: "renewal_due",
        nextFollowUpOn: "2026-08-25",
        assignedOwnerName: "Taylor Reed",
        campaignKey: null,
      }],
    });
    expect(rpc.mock.calls).toEqual(expect.arrayContaining([
      ["get_campaign_renewal_candidates", { p_org_id: organizationId, p_limit: 100 }],
      ["get_active_renewal_opportunities", { p_org_id: organizationId, p_limit: 100 }],
    ]));
  });

  it("accepts only personal candidate scope for a salesperson", async () => {
    arrange([{ ...candidate, queue_scope: "personal" }], [], "salesperson");
    await expect(loadRenewalPipeline()).resolves.toMatchObject({
      candidates: [{ queueScope: "personal" }],
    });

    arrange([candidate], [], "salesperson");
    await expect(loadRenewalPipeline()).rejects.toBeInstanceOf(RenewalPipelineQueryError);
  });

  it.each(["designer", "finance"])(
    "returns the authoritative empty pipeline for the %s role",
    async (role) => {
      arrange([], [], role);
      await expect(loadRenewalPipeline()).resolves.toEqual({
        candidates: [],
        activeOpportunities: [],
      });
    },
  );

  it("rejects renewal rows returned for a role that cannot view sales work", async () => {
    arrange([candidate], [], "designer");
    await expect(loadRenewalPipeline()).rejects.toBeInstanceOf(RenewalPipelineQueryError);
  });

  it("fails closed for an unknown role", async () => {
    arrange([], [], "external");
    await expect(loadRenewalPipeline()).rejects.toBeInstanceOf(RenewalPipelineQueryError);
  });

  it.each([
    ["extra candidate field", [{ ...candidate, organization_id: organizationId }], []],
    ["unsafe candidate label", [{ ...candidate, advertiser_name: organizationId }], []],
    ["non-opaque candidate", [{ ...candidate, candidate_key: organizationId }], []],
    ["duplicate candidate", [candidate, candidate], []],
    ["won opportunity", [], [{ ...opportunity, stage: "won" }]],
    ["invalid follow-up date", [], [{ ...opportunity, next_follow_up_on: "2026-02-30" }]],
    ["extra opportunity field", [], [{ ...opportunity, advertiser_id: organizationId }]],
    ["reserved opportunity without destination", [], [{ ...opportunity, stage: "reserved" }]],
    ["unreserved opportunity with destination", [], [{ ...opportunity, campaign_key: campaignKey }]],
  ])("rejects %s", async (_label, candidates, opportunities) => {
    arrange(candidates, opportunities);
    await expect(loadRenewalPipeline()).rejects.toBeInstanceOf(RenewalPipelineQueryError);
  });

  it.each([
    "get_campaign_renewal_candidates",
    "get_active_renewal_opportunities",
  ])("fails closed when %s fails", async (failedRpc) => {
    arrange([], [], "owner", failedRpc);
    const error = await loadRenewalPipeline().catch((caught) => caught);
    expect(error).toBeInstanceOf(RenewalPipelineQueryError);
    expect(String(error)).not.toContain("private database detail");
  });

  it("rejects invalid limits before resolving context", async () => {
    await expect(loadRenewalPipeline(201)).rejects.toBeInstanceOf(RenewalPipelineQueryError);
    expect(mockedGetCurrentContext).not.toHaveBeenCalled();
  });
});

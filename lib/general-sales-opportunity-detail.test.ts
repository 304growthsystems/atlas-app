import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ context: vi.fn() }));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));

import {
  GeneralSalesOpportunityQueryError,
  loadGeneralSalesClientOpportunities,
  loadGeneralSalesOpportunityDetail,
  loadGeneralSalesWonClientReview,
} from "./general-sales-opportunities";
import { ApplicationQueryError } from "./query";

const opportunityKey = `msp1_${"a".repeat(64)}`;
const ownerKey = `msp1_${"b".repeat(64)}`;
const serviceKey = `msp1_${"c".repeat(64)}`;
const leadKey = `msp1_${"d".repeat(64)}`;
const clientKey = `msp1_${"e".repeat(64)}`;
const detailRow = {
  opportunity_key: opportunityKey,
  title: "Website growth proposal",
  party_kind: "client",
  party_name: "Atlas Dental",
  stage: "proposal",
  owner_key: ownerKey,
  owner_name: "Sam Sales",
  next_action: "Review proposal",
  next_action_due_at: "2026-08-27T14:30:00.000Z",
  local_due_on: "2026-08-27",
  urgency_code: "upcoming",
  primary_service_key: serviceKey,
  primary_service_name: "Website Care",
  additional_service_keys: [],
  service_names: ["Website Care"],
  estimated_value_cents: "250000",
  currency: "USD",
  can_view_value: true,
  version: 2,
  source_type: "managed_lead",
  source_lead_key: leadKey,
  source_lead_label: "Atlas Dental Lead",
  valid_transitions: ["decision", "lost"],
  blockers: [],
  event_type: "updated",
  event_stage: "proposal",
  event_owner_key: ownerKey,
  event_owner_name: "Sam Sales",
  event_next_action: "Review proposal",
  event_next_action_due_at: "2026-08-27T14:30:00.000Z",
  event_primary_service_key: serviceKey,
  event_service_keys: [serviceKey],
  event_service_names: ["Website Care"],
  event_estimated_value_cents: "250000",
  event_currency: "USD",
  event_version: 2,
  event_occurred_at: "2026-08-24T14:30:00.000Z",
  history_count: 1,
  history_truncated: false,
  evaluation_complete: true,
};

function arrange(data: unknown, error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data, error });
  mocks.context.mockResolvedValue({
    organizationId: "10000000-0000-4000-8000-000000000001",
    supabase: { rpc },
  });
  return rpc;
}

beforeEach(() => vi.clearAllMocks());

describe("General Sales focused projections", () => {
  it("parses strict detail, exact Lead lineage, blockers, and immutable history", async () => {
    const rpc = arrange([detailRow]);
    await expect(loadGeneralSalesOpportunityDetail(opportunityKey)).resolves.toEqual(
      expect.objectContaining({
        opportunityKey,
        partyKind: "client",
        sourceLeadKey: leadKey,
        validTransitions: ["decision", "lost"],
        history: [expect.objectContaining({ version: 2, eventType: "updated" })],
      }),
    );
    expect(rpc).toHaveBeenCalledWith("get_general_sales_opportunity_detail", {
      p_org_id: "10000000-0000-4000-8000-000000000001",
      p_opportunity_key: opportunityKey,
    });
  });

  it("preserves the immutable Won Client linkage event after completion", async () => {
    arrange([{ ...detailRow, event_type: "won_client_linked", event_stage: "won" }]);
    await expect(loadGeneralSalesOpportunityDetail(opportunityKey)).resolves.toEqual(
      expect.objectContaining({
        history: [expect.objectContaining({ eventType: "won_client_linked", stage: "won" })],
      }),
    );
  });

  it.each([
    { ...detailRow, organization_id: "private" },
    { ...detailRow, source_lead_key: "msp1_forged" },
    { ...detailRow, owner_name: "10000000-0000-4000-8000-000000000001" },
    { ...detailRow, can_view_value: false },
    { ...detailRow, history_count: 2 },
  ])("fails closed for malformed detail rows", async (row) => {
    arrange([row]);
    const result = loadGeneralSalesOpportunityDetail(opportunityKey);
    await expect(result).rejects.toBeInstanceOf(GeneralSalesOpportunityQueryError);
    await expect(result).rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("parses exact Client-linked opportunity evidence and value projection", async () => {
    const row = {
      opportunity_key: opportunityKey,
      title: "Website growth proposal",
      opportunity_stage: "proposal",
      owner_name: "Sam Sales",
      next_action: "Review proposal",
      next_action_due_at: "2026-08-27T14:30:00.000Z",
      local_due_on: "2026-08-27",
      urgency_code: "upcoming",
      primary_service_name: "Website Care",
      estimated_value_cents: null,
      currency: null,
      can_view_value: false,
      opportunity_version: 2,
      evaluated_opportunity_count: 1,
      is_truncated: false,
      evaluation_complete: true,
    };
    arrange([row]);
    await expect(loadGeneralSalesClientOpportunities(
      "20000000-0000-4000-8000-000000000001",
    )).resolves.toEqual({
      opportunities: [expect.objectContaining({
        opportunityKey, canViewValue: false, estimatedValueCents: null,
      })],
      evaluatedOpportunityCount: 1,
      isTruncated: false,
      evaluationComplete: true,
    });
  });

  it("parses bounded deterministic Won Client review evidence", async () => {
    const rpc = arrange([{
      client_key: clientKey,
      client_name: "Atlas Dental",
      is_exact_name_match: true,
      linked_client_key: null,
      linked_client_name: null,
      candidate_count: 1,
      exact_match_count: 1,
      is_truncated: false,
      evaluation_complete: true,
    }]);
    await expect(loadGeneralSalesWonClientReview(opportunityKey)).resolves.toEqual({
      linkedClientKey: null,
      linkedClientName: null,
      candidates: [{
        clientKey, clientName: "Atlas Dental", isExactNameMatch: true,
      }],
      candidateCount: 1,
      exactMatchCount: 1,
      isTruncated: false,
      evaluationComplete: true,
    });
    expect(rpc).toHaveBeenCalledWith("get_general_sales_won_client_review", {
      p_org_id: "10000000-0000-4000-8000-000000000001",
      p_opportunity_key: opportunityKey,
      p_limit: 200,
    });
  });
});

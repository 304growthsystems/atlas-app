import { describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

import {
  loadManagedSalesOpportunityPortfolio,
  ManagedSalesOpportunityPortfolioQueryError,
} from "./managed-sales-opportunity-portfolio";

const itemKey = `msp1_${"a".repeat(64)}`;
const metadata = {
  evaluated_relationship_count: 2,
  evaluated_opportunity_count: 3,
  is_applicable: true,
  is_truncated: false,
  evaluation_complete: true,
};
const row = {
  item_key: itemKey,
  queue_code: "human_action_required",
  urgency_code: "overdue",
  responsibility_code: "provider_operator",
  managed_client_name: "Fictional Dental Group",
  party_name: "Atlas Dental",
  opportunity_title: "Website growth proposal",
  opportunity_stage: "new",
  owner_name: "Current operator",
  next_action: "Schedule discovery",
  next_action_due_at: "2026-08-24T15:00:00.000Z",
  primary_service_name: "Website Care",
  correlation_code: "converted_lead",
  ...metadata,
};

function client(data: unknown, error: unknown = null) {
  return { rpc: vi.fn().mockResolvedValue({ data, error }) };
}

describe("Managed Sales Opportunity Portfolio projection", () => {
  it("parses strict active attention without commercial or private lineage", async () => {
    const rpcClient = client([row]);
    await expect(loadManagedSalesOpportunityPortfolio(rpcClient)).resolves.toEqual({
      items: [expect.objectContaining({
        itemKey,
        stage: "new",
        correlation: "converted_lead",
        nextAction: "Schedule discovery",
      })],
      evaluatedRelationshipCount: 2,
      evaluatedOpportunityCount: 3,
      isApplicable: true,
      isTruncated: false,
      evaluationComplete: true,
      resultsComplete: true,
    });
    expect(rpcClient.rpc).toHaveBeenCalledWith(
      "get_managed_sales_opportunity_portfolio",
      { p_limit: 100 },
    );
    expect(JSON.stringify((await loadManagedSalesOpportunityPortfolio(rpcClient)).items))
      .not.toMatch(/estimated|currency|leadKey|contact|email|phone/i);
  });

  it("accepts explicit non-applicability without manufacturing a Sales zero", async () => {
    const sentinel = Object.fromEntries(Object.keys(row).map((key) => [key, null]));
    Object.assign(sentinel, {
      evaluated_relationship_count: 0,
      evaluated_opportunity_count: 0,
      is_applicable: false,
      is_truncated: false,
      evaluation_complete: true,
    });
    await expect(loadManagedSalesOpportunityPortfolio(client([sentinel])))
      .resolves.toMatchObject({ items: [], isApplicable: false, resultsComplete: true });
  });

  it.each([
    [{ ...row, estimated_value_cents: "990000" }],
    [{ ...row, item_key: "msp1_forged" }],
    [{ ...row, party_name: "10000000-0000-4000-8000-000000000001" }],
    [{ ...row, queue_code: "sales_action_required" }],
    [{ ...row, opportunity_stage: "won" }],
    [{ ...row, is_truncated: true, evaluation_complete: true }],
  ])("fails closed for malformed or overbroad rows", async (rows) => {
    await expect(loadManagedSalesOpportunityPortfolio(client(rows)))
      .rejects.toBeInstanceOf(ManagedSalesOpportunityPortfolioQueryError);
  });
});

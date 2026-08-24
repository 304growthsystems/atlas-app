import { describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

import {
  loadManagedLeadPortfolio,
  ManagedLeadPortfolioQueryError,
} from "./managed-lead-portfolio";

const itemKey = `msp1_${"a".repeat(64)}`;
const metadata = {
  evaluated_relationship_count: 2,
  evaluated_lead_count: 4,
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
  business_name: "Atlas Dental",
  source_label: "Referral",
  attention_code: "follow_up_overdue",
  assigned_operator_name: "Pat Operator",
  lead_stage: "follow_up",
  next_follow_up_on: "2026-08-23",
  ...metadata,
};

function client(data: unknown, error: unknown = null) {
  return { rpc: vi.fn().mockResolvedValue({ data, error }) };
}

describe("Managed Lead Portfolio projection", () => {
  it("parses bounded attention without broad contact data", async () => {
    const rpcClient = client([row, {
      ...row,
      item_key: `msp1_${"b".repeat(64)}`,
      queue_code: "upcoming",
      urgency_code: "upcoming",
      business_name: "Northside Dental",
      attention_code: "follow_up_upcoming",
      next_follow_up_on: "2026-08-27",
    }]);
    await expect(loadManagedLeadPortfolio(rpcClient)).resolves.toEqual({
      items: [
        expect.objectContaining({ itemKey, businessName: "Atlas Dental", sourceLabel: "Referral", urgency: "overdue" }),
        expect.objectContaining({ businessName: "Northside Dental", attention: "follow_up_upcoming", urgency: "upcoming" }),
      ],
      evaluatedRelationshipCount: 2,
      evaluatedLeadCount: 4,
      isApplicable: true,
      isTruncated: false,
      evaluationComplete: true,
      resultsComplete: true,
    });
    expect(rpcClient.rpc).toHaveBeenCalledWith("get_managed_lead_portfolio", { p_limit: 100 });
    expect(JSON.stringify((await loadManagedLeadPortfolio(rpcClient)).items))
      .not.toMatch(/contact|email|phone|context/i);
  });

  it("accepts an exact non-applicable Sales sentinel as complete", async () => {
    const sentinel = Object.fromEntries(Object.keys(row).map((key) => [key, null]));
    Object.assign(sentinel, {
      evaluated_relationship_count: 0,
      evaluated_lead_count: 0,
      is_applicable: false,
      is_truncated: false,
      evaluation_complete: true,
    });
    await expect(loadManagedLeadPortfolio(client([sentinel]))).resolves.toEqual({
      items: [],
      evaluatedRelationshipCount: 0,
      evaluatedLeadCount: 0,
      isApplicable: false,
      isTruncated: false,
      evaluationComplete: true,
      resultsComplete: true,
    });
  });

  it("keeps applicable incomplete evaluation non-complete", async () => {
    const sentinel = Object.fromEntries(Object.keys(row).map((key) => [key, null]));
    Object.assign(sentinel, {
      evaluated_relationship_count: 1,
      evaluated_lead_count: 1,
      is_applicable: true,
      is_truncated: false,
      evaluation_complete: false,
    });
    await expect(loadManagedLeadPortfolio(client([sentinel]))).resolves.toMatchObject({
      isApplicable: true,
      evaluationComplete: false,
      resultsComplete: false,
    });
  });

  it.each([
    { rows: [{ ...row, contact_email: "private@example.com" }] },
    { rows: [{ ...row, item_key: "msp1_forged" }] },
    { rows: [{ ...row, business_name: "10000000-0000-4000-8000-000000000001" }] },
    { rows: [{ ...row, queue_code: "upcoming", urgency_code: "overdue" }] },
    { rows: [{ ...row, attention_code: "invented_attention" }] },
    { rows: [{ ...row, is_applicable: false }] },
    { rows: [{ ...row, is_truncated: true, evaluation_complete: true }] },
    { rows: [{ ...row }, { ...row, evaluated_lead_count: 5 }] },
  ])("fails closed for malformed or inconsistent rows", async ({ rows }) => {
    await expect(loadManagedLeadPortfolio(client(rows))).rejects.toBeInstanceOf(
      ManagedLeadPortfolioQueryError,
    );
  });

  it("fails closed for invalid bounds and RPC failures", async () => {
    await expect(loadManagedLeadPortfolio(client([]), 0)).rejects.toBeInstanceOf(
      ManagedLeadPortfolioQueryError,
    );
    await expect(loadManagedLeadPortfolio(client(null, { message: "private SQL" })))
      .rejects.toThrow("Managed Lead attention could not be loaded");
  });
});

import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: vi.fn() }));

import { getCurrentContext } from "@/lib/auth";
import {
  loadProviderWonSaleOnboardingPortfolio,
  loadWonSaleOnboardingPortfolio,
  WonSaleOnboardingPortfolioQueryError,
} from "./won-sale-onboarding-portfolio";

const organizationId = "20000000-0000-4000-8000-000000000001";
const opportunityKey = `msp1_${"a".repeat(64)}`;

const row = (overrides: Record<string, unknown> = {}) => ({
  opportunity_key: opportunityKey,
  opportunity_title: "Website growth agreement",
  client_name: "Fictional Harbor Dental",
  won_version: 4,
  decision_outcome: "services_confirmed",
  sold_service_count: 2,
  handoff_count: 1,
  attention_code: "service_handoff_required",
  operational_details_available: true,
  evaluated_count: 1,
  is_truncated: false,
  evaluation_complete: true,
  ...overrides,
});

function arrange(data: unknown, error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data, error });
  vi.mocked(getCurrentContext).mockResolvedValue({ organizationId, supabase: { rpc } } as never);
  return rpc;
}

describe("Won-Sale onboarding portfolio DAL", () => {
  beforeEach(() => vi.clearAllMocks());

  it("uses selected-Organization context and derives partial handoff state", async () => {
    const rpc = arrange([row()]);
    await expect(loadWonSaleOnboardingPortfolio()).resolves.toEqual({
      items: [{
        opportunityKey,
        opportunityTitle: "Website growth agreement",
        clientName: "Fictional Harbor Dental",
        wonVersion: 4,
        state: "partially_handed_off",
        soldServiceCount: 2,
        handoffCount: 1,
        operationalDetailsAvailable: true,
      }],
      evaluatedCount: 1,
      isTruncated: false,
      evaluationComplete: true,
      resultsComplete: true,
    });
    expect(rpc).toHaveBeenCalledWith("get_managed_won_sale_onboarding_portfolio", {
      p_org_id: organizationId,
      p_limit: 100,
    });
  });

  it.each([
    row({ decision_outcome: null, sold_service_count: 0, handoff_count: 0, attention_code: "decision_required" }),
    row({ sold_service_count: 2, handoff_count: 0 }),
  ])("accepts authoritative decision-required and confirmed-Service states %#", async (value) => {
    arrange([value]);
    await expect(loadWonSaleOnboardingPortfolio()).resolves.toMatchObject({
      items: [{
        state: value.attention_code === "decision_required"
          ? "decision_required" : "services_confirmed",
      }],
    });
  });

  it("accepts a complete empty sentinel without inventing terminal rows", async () => {
    arrange([row({
      opportunity_key: null, opportunity_title: null, client_name: null,
      won_version: null, decision_outcome: null, sold_service_count: 0,
      handoff_count: 0, attention_code: null, evaluated_count: 0,
    })]);
    await expect(loadWonSaleOnboardingPortfolio()).resolves.toMatchObject({
      items: [], evaluatedCount: 0, resultsComplete: true,
    });
  });

  it("accepts a redacted Sales-only row without deriving partial progress", async () => {
    arrange([row({ handoff_count: null, operational_details_available: false })]);
    await expect(loadWonSaleOnboardingPortfolio()).resolves.toMatchObject({
      items: [{
        state: "services_confirmed",
        handoffCount: null,
        operationalDetailsAvailable: false,
      }],
    });
  });

  it.each([
    row({ organization_id: organizationId }),
    row({ opportunity_title: organizationId }),
    row({ attention_code: "service_handoff_required", decision_outcome: "no_onboarding" }),
    row({ handoff_count: 2 }),
    row({ handoff_count: null }),
    row({ operational_details_available: false, handoff_count: 1 }),
    row({ is_truncated: true, evaluation_complete: true }),
  ])("rejects expanded, unsafe, contradictory, or false-complete rows %#", async (value) => {
    arrange([value]);
    await expect(loadWonSaleOnboardingPortfolio())
      .rejects.toBeInstanceOf(WonSaleOnboardingPortfolioQueryError);
  });
});

describe("provider Won-Sale onboarding portfolio DAL", () => {
  const providerRow = (overrides: Record<string, unknown> = {}) => {
    return {
      item_key: opportunityKey,
      opportunity_title: "Website growth agreement",
      managed_client_name: "Fictional Harbor Dental",
      won_version: 4,
      decision_outcome: "services_confirmed",
      attention_code: "service_handoff_partial",
      operational_details_available: true,
      sold_service_count: 2,
      resolved_service_count: 1,
      evaluated_relationship_count: 2,
      evaluated_opportunity_count: 1,
      is_applicable: true,
      is_truncated: false,
      evaluation_complete: true,
      ...overrides,
    };
  };

  it("uses only the provider RPC and preserves row-level authority", async () => {
    const rpc = vi.fn().mockResolvedValue({ data: [providerRow()], error: null });
    await expect(loadProviderWonSaleOnboardingPortfolio({ rpc })).resolves.toMatchObject({
      items: [{
        itemKey: opportunityKey,
        clientName: "Fictional Harbor Dental",
        state: "partially_handed_off",
        handoffCount: 1,
        operationalDetailsAvailable: true,
      }],
      evaluatedRelationshipCount: 2,
      evaluatedOpportunityCount: 1,
      isApplicable: true,
      resultsComplete: true,
    });
    expect(rpc).toHaveBeenCalledWith("get_provider_won_sale_onboarding_portfolio", {
      p_limit: 100,
    });
  });

  it("accepts a Sales-only blocker and explicit non-applicability", async () => {
    const rpc = vi.fn()
      .mockResolvedValueOnce({
        data: [providerRow({
          sold_service_count: null,
          resolved_service_count: null,
          operational_details_available: false,
          attention_code: "service_delivery_scope_required",
        })], error: null,
      })
      .mockResolvedValueOnce({
        data: [providerRow({
          item_key: null, opportunity_title: null, managed_client_name: null,
          won_version: null, decision_outcome: null, sold_service_count: null,
          resolved_service_count: null, attention_code: null,
          operational_details_available: false,
          evaluated_relationship_count: 0, evaluated_opportunity_count: 0,
          is_applicable: false,
        })], error: null,
      });
    await expect(loadProviderWonSaleOnboardingPortfolio({ rpc })).resolves.toMatchObject({
      items: [{ handoffCount: null, operationalDetailsAvailable: false }],
    });
    await expect(loadProviderWonSaleOnboardingPortfolio({ rpc })).resolves.toMatchObject({
      items: [], evaluatedRelationshipCount: 0, isApplicable: false,
      resultsComplete: true,
    });
  });

  it("does not turn incomplete non-applicability into a healthy result", async () => {
    const rpc = vi.fn().mockResolvedValue({
      data: [providerRow({
        item_key: null, opportunity_title: null, managed_client_name: null,
        won_version: null, decision_outcome: null, sold_service_count: null,
        resolved_service_count: null, attention_code: null,
        operational_details_available: false,
        evaluated_relationship_count: 1, evaluated_opportunity_count: 0,
        is_applicable: false, evaluation_complete: false,
      })],
      error: null,
    });
    await expect(loadProviderWonSaleOnboardingPortfolio({ rpc })).resolves.toMatchObject({
      items: [], isApplicable: false, evaluationComplete: false,
      resultsComplete: false,
    });
  });

  it.each([null, true])(
    "rejects a zero-candidate sentinel with operational details %s",
    async (operationalDetailsAvailable) => {
      const rpc = vi.fn().mockResolvedValue({
        data: [providerRow({
          item_key: null, opportunity_title: null, managed_client_name: null,
          won_version: null, decision_outcome: null, sold_service_count: null,
          resolved_service_count: null, attention_code: null,
          operational_details_available: operationalDetailsAvailable,
          evaluated_relationship_count: 0, evaluated_opportunity_count: 0,
          is_applicable: false,
        })],
        error: null,
      });
      await expect(loadProviderWonSaleOnboardingPortfolio({ rpc }))
        .rejects.toBeInstanceOf(WonSaleOnboardingPortfolioQueryError);
    },
  );

  it.each([
    providerRow({ organization_id: organizationId }),
    providerRow({ is_applicable: false }),
    providerRow({ operational_details_available: false }),
    providerRow({ attention_code: "service_handoff_required", resolved_service_count: 1 }),
  ])("rejects expanded or contradictory provider rows %#", async (value) => {
    const rpc = vi.fn().mockResolvedValue({ data: [value], error: null });
    await expect(loadProviderWonSaleOnboardingPortfolio({ rpc }))
      .rejects.toBeInstanceOf(WonSaleOnboardingPortfolioQueryError);
  });
});

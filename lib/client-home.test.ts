import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));
const mocks = vi.hoisted(() => ({ getCurrentContext: vi.fn(), rpc: vi.fn() }));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));

import { clientHomeEvaluation, loadClientHome } from "./client-home";
import { ApplicationQueryError } from "./query";

const organizationId = "10000000-0000-4000-8000-000000000001";
const baseRow = {
  section_code: "needs_attention",
  reason_code: "client_request_waiting",
  client_name: "Acme Dental",
  service_name: null,
  headline_text: "Approve the updated homepage.",
  detail_text: "Please respond through the agreed Client Request channel.",
  relevant_on: "2028-08-23",
  operator_summary_text: null,
  operator_priorities_text: null,
  destination_kind: "client_request",
  destination_key: `msp1_${"a".repeat(64)}`,
  organization_timezone: "America/New_York",
  evaluated_source_count: 1,
  is_truncated: false,
  evaluation_complete: true,
  sales_evaluation_state: "complete",
  onboarding_evaluation_state: "complete",
  request_evaluation_state: "complete",
  delivery_evaluation_state: "complete",
  report_evaluation_state: "complete",
};

function arrange(data: unknown, error: unknown = null) {
  mocks.rpc.mockResolvedValue({ data, error });
  mocks.getCurrentContext.mockResolvedValue({
    organizationId, supabase: { rpc: mocks.rpc },
  });
}

beforeEach(() => {
  vi.clearAllMocks();
  arrange([baseRow]);
});

describe("Client Home loader", () => {
  it("strictly parses bounded safe rows and retains evaluation metadata", async () => {
    const items = await loadClientHome(40);
    expect(items).toEqual([{
      section: "needs_attention",
      reason: "client_request_waiting",
      clientName: "Acme Dental",
      serviceName: null,
      headline: "Approve the updated homepage.",
      detail: "Please respond through the agreed Client Request channel.",
      relevantOn: "2028-08-23",
      operatorSummary: null,
      operatorPriorities: null,
      destination: { kind: "client_request", key: `msp1_${"a".repeat(64)}` },
    }]);
    expect(clientHomeEvaluation(items)).toEqual({
      organizationTimezone: "America/New_York",
      evaluatedSourceCount: 1,
      isTruncated: false,
      evaluationComplete: true,
      salesState: "complete",
      onboardingState: "complete",
      requestState: "complete",
      deliveryState: "complete",
      reportState: "complete",
    });
    expect(mocks.rpc).toHaveBeenCalledWith("get_client_home", {
      p_org_id: organizationId, p_limit: 40,
    });
  });

  it("accepts complete and timezone-incomplete zero-item sentinels", async () => {
    const sentinel = Object.fromEntries(Object.keys(baseRow).map((key) => [key, null]));
    arrange([{ ...sentinel, organization_timezone: "America/New_York", evaluated_source_count: 0,
      is_truncated: false, evaluation_complete: true,
      sales_evaluation_state: "non_applicable",
      onboarding_evaluation_state: "non_applicable",
      request_evaluation_state: "complete",
      delivery_evaluation_state: "non_applicable",
      report_evaluation_state: "non_applicable" }]);
    const complete = await loadClientHome();
    expect(complete).toEqual([]);
    expect(clientHomeEvaluation(complete).evaluationComplete).toBe(true);

    arrange([{ ...sentinel, evaluated_source_count: 0, is_truncated: false,
      evaluation_complete: false, sales_evaluation_state: "non_applicable",
      onboarding_evaluation_state: "non_applicable",
      request_evaluation_state: "unavailable",
      delivery_evaluation_state: "non_applicable",
      report_evaluation_state: "non_applicable" }]);
    const incomplete = await loadClientHome();
    expect(incomplete).toEqual([]);
    expect(clientHomeEvaluation(incomplete).evaluationComplete).toBe(false);
  });

  it("accepts aggregate Sales and onboarding evidence without destinations", async () => {
    arrange([{
      ...baseRow, section_code: "new_business", reason_code: "won_opportunity",
      client_name: "Acme Dental", headline_text: "New business was recently won",
      detail_text: "1 Opportunity reached WON in the last 30 days.",
      relevant_on: null, destination_kind: null, destination_key: null,
    }, {
      ...baseRow, section_code: "new_services", reason_code: "service_activated",
      client_name: "Acme Dental", service_name: "Website Care",
      headline_text: "Website Care is now active.",
      detail_text: "First delivery work has begun.", destination_kind: null,
      destination_key: null, evaluated_source_count: 2,
    }].map((row) => ({ ...row, evaluated_source_count: 2 })));
    const result = await loadClientHome();
    expect(result).toMatchObject([
      { section: "new_business", reason: "won_opportunity", destination: null },
      { section: "new_services", reason: "service_activated", destination: null },
    ]);
  });

  it("accepts finalized report narrative only on the latest-report row", async () => {
    arrange([{ ...baseRow, section_code: "latest_report", reason_code: "finalized_service_report",
      service_name: "Website Care", headline_text: "Your latest finalized Service report is ready.",
      detail_text: "This is an immutable finalized report snapshot.",
      operator_summary_text: "Delivery stayed on schedule.",
      operator_priorities_text: "Review the next campaign brief.",
      destination_kind: "service_report",
      destination_key: `msp1_${"b".repeat(64)}` }]);
    await expect(loadClientHome()).resolves.toMatchObject([{
      section: "latest_report", operatorSummary: "Delivery stayed on schedule.",
    }]);
  });

  it.each([
    [{ ...baseRow, extra_private_id: organizationId }],
    [{ ...baseRow, client_name: organizationId }],
    [{ ...baseRow, headline_text: "Task is ready" }],
    [{ ...baseRow, headline_text: "password: should-not-render" }],
    [{ ...baseRow, relevant_on: "2028-02-30" }],
    [{ ...baseRow, evaluation_complete: false }],
    [{ ...baseRow, operator_summary_text: "Unexpected draft note" }],
    [{ ...baseRow, destination_key: `msp1_${"a".repeat(63)}` }],
    [{ ...baseRow, reason_code: "scheduled_service" }],
    [{ ...baseRow, sales_evaluation_state: "unavailable" }],
    [{ ...baseRow, onboarding_evaluation_state: "incomplete" }],
    [{ ...baseRow, report_evaluation_state: "unavailable", evaluation_complete: false }],
    [{ ...baseRow, section_code: "new_business", reason_code: "service_setup",
      destination_kind: null, destination_key: null }],
  ])("fails closed for malformed or over-broad payload %#", async (rows) => {
    arrange(rows);
    await expect(loadClientHome()).rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("rejects invalid bounds before trusted context lookup", async () => {
    await expect(loadClientHome(51)).rejects.toBeInstanceOf(ApplicationQueryError);
    expect(mocks.getCurrentContext).not.toHaveBeenCalled();
  });

  it("redacts database failures", async () => {
    arrange(null, { code: "XX000", message: `private ${organizationId}` });
    const error = await loadClientHome().catch((value) => value);
    expect(error).toBeInstanceOf(ApplicationQueryError);
    expect(String(error)).not.toContain("private");
    expect(String(error)).not.toContain(organizationId);
  });
});

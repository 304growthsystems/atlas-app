import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

const mocks = vi.hoisted(() => ({ getCurrentContext: vi.fn() }));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));

import {
  ClientSalesServiceLineageQueryError,
  loadClientSalesServiceLineage,
} from "./client-sales-service-lineage";

const clientId = "40000000-0000-4000-8000-000000000001";
const opportunityKey = `msp1_${"a".repeat(64)}`;
const resolutionKey = `msp1_${"b".repeat(64)}`;
const rpc = vi.fn();

function row(overrides: Record<string, unknown> = {}) {
  return {
    opportunity_key: opportunityKey,
    opportunity_title: "Website care agreement",
    sales_owner_name: "Sam Sales",
    won_at: "2028-01-02T16:00:00.000Z",
    decision_outcome: "services_confirmed",
    decision_recorded_at: "2028-01-03T14:00:00.000Z",
    service_code: "website_care",
    service_name: "Website Care",
    onboarding_status: "playbook_handoff_completed",
    resolution_key: resolutionKey,
    client_service_status: "active",
    playbook_name: "Website Care Delivery",
    playbook_version: 4,
    first_due_on: "2028-01-10",
    current_obligation_state: "active",
    evaluated_count: 1,
    is_truncated: false,
    evaluation_complete: true,
    ...overrides,
  };
}

beforeEach(() => {
  vi.clearAllMocks();
  mocks.getCurrentContext.mockResolvedValue({
    organizationId: "10000000-0000-4000-8000-000000000001",
    supabase: { rpc },
  });
});

describe("loadClientSalesServiceLineage", () => {
  it("strictly parses exact V2 Playbook lineage and discards resolution identity", async () => {
    rpc.mockResolvedValue({ data: [row()], error: null });
    const snapshot = await loadClientSalesServiceLineage(clientId);
    expect(snapshot).toEqual({
      opportunities: [{
        opportunityKey,
        opportunityTitle: "Website care agreement",
        ownerName: "Sam Sales",
        wonAt: "2028-01-02T16:00:00.000Z",
        decisionOutcome: "services_confirmed",
        decisionRecordedAt: "2028-01-03T14:00:00.000Z",
        onboardingStatus: null,
        services: [{
          serviceName: "Website Care",
          onboardingStatus: "playbook_handoff_completed",
          clientServiceStatus: "active",
          playbookName: "Website Care Delivery",
          playbookVersion: 4,
          firstDueOn: "2028-01-10",
          currentObligationState: "active",
        }],
      }],
      evaluatedRowCount: 1,
      isTruncated: false,
      evaluationComplete: true,
    });
    expect(JSON.stringify(snapshot)).not.toContain(resolutionKey);
    expect(rpc).toHaveBeenCalledWith("get_client_sales_service_lineage_v2", {
      p_org_id: "10000000-0000-4000-8000-000000000001",
      p_client_key: clientId,
      p_limit: 100,
    });
  });

  it("distinguishes an existing Service link from an unresolved handoff", async () => {
    rpc.mockResolvedValueOnce({ data: [row({
      onboarding_status: "existing_service_linked",
      client_service_status: "paused",
      playbook_name: null,
      playbook_version: null,
      first_due_on: null,
      current_obligation_state: "no_obligations",
    })], error: null });
    await expect(loadClientSalesServiceLineage(clientId)).resolves.toMatchObject({
      opportunities: [{ services: [{
        onboardingStatus: "existing_service_linked",
        clientServiceStatus: "paused",
        playbookName: null,
        currentObligationState: "no_obligations",
      }] }],
    });

    rpc.mockResolvedValueOnce({ data: [row({
      onboarding_status: "service_handoff_required",
      resolution_key: null,
      client_service_status: null,
      playbook_name: null,
      playbook_version: null,
      first_due_on: null,
      current_obligation_state: null,
    })], error: null });
    await expect(loadClientSalesServiceLineage(clientId)).resolves.toMatchObject({
      opportunities: [{ services: [{
        onboardingStatus: "service_handoff_required",
        clientServiceStatus: null,
      }] }],
    });
  });

  it.each([
    ["decision required", "decision_required", null, null],
    ["no onboarding", "no_onboarding", "no_onboarding", "2028-01-03T14:00:00.000Z"],
  ])("parses the %s terminal decision row", async (
    _label, onboardingStatus, decisionOutcome, decisionRecordedAt,
  ) => {
    rpc.mockResolvedValue({ data: [row({
      decision_outcome: decisionOutcome,
      decision_recorded_at: decisionRecordedAt,
      service_code: null,
      service_name: null,
      onboarding_status: onboardingStatus,
      resolution_key: null,
      client_service_status: null,
      playbook_name: null,
      playbook_version: null,
      first_due_on: null,
      current_obligation_state: null,
    })], error: null });
    await expect(loadClientSalesServiceLineage(clientId)).resolves.toMatchObject({
      opportunities: [{
        decisionOutcome,
        decisionRecordedAt,
        onboardingStatus,
        services: [],
      }],
    });
  });

  it.each([
    ["unknown column", row({ private_provider_note: "do not expose" })],
    ["raw UUID in title", row({ opportunity_title: clientId })],
    ["missing resolution", row({ resolution_key: null })],
    ["Playbook on existing link", row({ onboarding_status: "existing_service_linked" })],
    ["obligation on unresolved handoff", row({
      onboarding_status: "service_handoff_required", resolution_key: null,
      client_service_status: null, playbook_name: null, playbook_version: null,
      first_due_on: null,
    })],
  ])("fails closed for %s", async (_label, unsafeRow) => {
    rpc.mockResolvedValue({ data: [unsafeRow], error: null });
    await expect(loadClientSalesServiceLineage(clientId))
      .rejects.toBeInstanceOf(ClientSalesServiceLineageQueryError);
  });

  it("returns truthful empty evidence and safely redacts query failures", async () => {
    rpc.mockResolvedValueOnce({ data: [], error: null });
    await expect(loadClientSalesServiceLineage(clientId)).resolves.toEqual({
      opportunities: [], evaluatedRowCount: 0, isTruncated: false,
      evaluationComplete: true,
    });
    rpc.mockResolvedValueOnce({ data: null, error: { message: "SQL raw secret" } });
    const error = await loadClientSalesServiceLineage(clientId).catch((value) => value);
    expect(error).toBeInstanceOf(ClientSalesServiceLineageQueryError);
    expect(String(error)).not.toContain("SQL raw secret");
  });
});

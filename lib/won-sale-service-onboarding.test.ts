import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: vi.fn() }));

import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError } from "@/lib/query";
import {
  executeWonSaleOnboardingDecision,
  executeWonSaleExistingServiceLink,
  executeWonSaleServiceHandoff,
  loadWonSaleHandoffOption,
  loadWonSaleExistingServiceLinkOption,
  loadWonSaleOnboardingStatus,
  wonSaleOnboardingFailure,
} from "./won-sale-service-onboarding";

const organizationId = "20000000-0000-4000-8000-000000000001";
const opportunityKey = `msp1_${"a".repeat(64)}`;
const serviceKey = `msp1_${"b".repeat(64)}`;
const decisionKey = `msp1_${"c".repeat(64)}`;
const playbookKey = `msp1_${"d".repeat(64)}`;
const ownerKey = `msp1_${"e".repeat(64)}`;
const handoffKey = `msp1_${"f".repeat(64)}`;
const clientServiceKey = `msp1_${"1".repeat(64)}`;
const resolutionKey = `msp1_${"2".repeat(64)}`;

const service = {
  service_key: serviceKey,
  service_code: "website_care",
  service_name: "Website Care",
  was_suggested: true,
  is_confirmed_sold: true,
  handoff_completed: false,
};

const statusRow = (overrides: Record<string, unknown> = {}) => ({
  opportunity_key: opportunityKey,
  opportunity_title: "Website growth agreement",
  client_name: "Fictional Harbor Dental",
  won_version: 4,
  decision_key: decisionKey,
  decision_outcome: "services_confirmed",
  decision_recorded_at: "2026-08-25T15:00:00.000Z",
  service_options: [service],
  handoff_count: 0,
  evaluation_complete: true,
  ...overrides,
});

function context(data: unknown, error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data: error ? null : data, error });
  vi.mocked(getCurrentContext).mockResolvedValue({
    organizationId,
    supabase: { rpc },
  } as never);
  return rpc;
}

describe("Won-Sale Service onboarding DAL", () => {
  beforeEach(() => vi.clearAllMocks());

  it("loads suggestion and explicit sold evidence through trusted Organization context", async () => {
    const rpc = context([statusRow()]);
    await expect(loadWonSaleOnboardingStatus(opportunityKey)).resolves.toEqual({
      opportunityKey,
      opportunityTitle: "Website growth agreement",
      clientName: "Fictional Harbor Dental",
      wonVersion: 4,
      decisionKey,
      decisionOutcome: "services_confirmed",
      decisionRecordedAt: "2026-08-25T15:00:00.000Z",
      services: [{
        serviceKey,
        serviceCode: "website_care",
        serviceName: "Website Care",
        wasSuggested: true,
        isConfirmedSold: true,
        handoffCompleted: false,
      }],
      handoffCount: 0,
      evaluationComplete: true,
    });
    expect(rpc).toHaveBeenCalledWith("get_won_sale_onboarding_status", {
      p_org_id: organizationId,
      p_opportunity_key: opportunityKey,
    });
  });

  it.each([
    statusRow({ hidden_internal_id: organizationId }),
    statusRow({ opportunity_title: organizationId }),
    statusRow({ service_options: [{ ...service, secret: "private" }] }),
    statusRow({ service_options: [{ ...service, handoff_completed: true, is_confirmed_sold: false }] }),
    statusRow({ decision_key: null }),
    statusRow({ decision_outcome: "no_onboarding" }),
  ])("rejects expanded, unsafe, or contradictory status rows %#", async (row) => {
    context([row]);
    await expect(loadWonSaleOnboardingStatus(opportunityKey))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("loads an exact active Playbook and eligible owner without raw identifiers", async () => {
    const rpc = context([{
      service_code: "website_care",
      service_name: "Website Care",
      playbook_key: playbookKey,
      playbook_version: 2,
      playbook_revision: 5,
      playbook_name: "Website Care Standard",
      eligible_owners: [{ owner_key: ownerKey, display_name: "Casey Owner", role: "owner" }],
      blocker_code: null,
    }]);
    await expect(loadWonSaleHandoffOption(opportunityKey, serviceKey)).resolves.toEqual({
      serviceCode: "website_care",
      serviceName: "Website Care",
      playbookKey,
      playbookVersion: 2,
      playbookRevision: 5,
      playbookName: "Website Care Standard",
      eligibleOwners: [{ ownerKey, displayName: "Casey Owner", role: "owner" }],
      blockerCode: null,
    });
    expect(rpc).toHaveBeenCalledWith("get_won_sale_service_handoff_options", {
      p_org_id: organizationId,
      p_opportunity_key: opportunityKey,
      p_service_key: serviceKey,
      p_limit: 200,
    });
  });

  it("loads only the exact safe existing active Service reconciliation option", async () => {
    const rpc = context([{
      service_code: "website_care",
      service_name: "Website Care",
      client_service_key: clientServiceKey,
      client_service_status: "active",
      primary_owner_name: "Casey Owner",
      started_on: "2026-08-01",
      blocker_code: null,
    }]);
    await expect(loadWonSaleExistingServiceLinkOption(opportunityKey, serviceKey)).resolves.toEqual({
      serviceCode: "website_care",
      serviceName: "Website Care",
      clientServiceKey,
      clientServiceStatus: "active",
      primaryOwnerName: "Casey Owner",
      startedOn: "2026-08-01",
      blockerCode: null,
    });
    expect(rpc).toHaveBeenCalledWith("get_won_sale_existing_service_link_option", {
      p_org_id: organizationId,
      p_opportunity_key: opportunityKey,
      p_service_key: serviceKey,
    });

    context([{ service_code: "website_care", service_name: "Website Care",
      client_service_key: clientServiceKey, client_service_status: "active",
      primary_owner_name: organizationId, started_on: "2026-08-01", blocker_code: null }]);
    await expect(loadWonSaleExistingServiceLinkOption(opportunityKey, serviceKey))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("preserves replay evidence while omitting decision and handoff keys", async () => {
    context([{
      opportunity_key: opportunityKey,
      decision_key: decisionKey,
      outcome: "services_confirmed",
      sold_service_count: 1,
      replayed: true,
    }]);
    const decision = await executeWonSaleOnboardingDecision({ p_operation_id: "test" });
    expect(decision).toMatchObject({ replayed: true, soldServiceCount: 1 });
    expect(JSON.stringify(decision)).not.toContain(decisionKey);

    context([{
      opportunity_key: opportunityKey,
      service_code: "website_care",
      handoff_key: handoffKey,
      client_service_status: "active",
      obligation_count: 2,
      request_count: 1,
      replayed: true,
    }]);
    const handoff = await executeWonSaleServiceHandoff({ p_operation_id: "test" });
    expect(handoff).toMatchObject({ replayed: true, obligationCount: 2, requestCount: 1 });
    expect(JSON.stringify(handoff)).not.toContain(handoffKey);

    context([{
      opportunity_key: opportunityKey,
      service_code: "website_care",
      resolution_key: resolutionKey,
      client_service_status: "active",
      replayed: true,
    }]);
    const link = await executeWonSaleExistingServiceLink({ p_operation_id: "test" });
    expect(link).toEqual({
      opportunityKey,
      serviceCode: "website_care",
      clientServiceStatus: "active",
      replayed: true,
    });
    expect(JSON.stringify(link)).not.toContain(resolutionKey);
  });

  it("rejects malformed routes before authority and maps only stable error tokens", async () => {
    await expect(loadWonSaleOnboardingStatus("msp1_forged"))
      .rejects.toBeInstanceOf(ApplicationQueryError);
    expect(getCurrentContext).not.toHaveBeenCalled();
    expect(wonSaleOnboardingFailure({
      message: "WON_SALE_ONBOARDING_STALE_VERSION private_revision_table",
    })).toBe("WON_SALE_ONBOARDING_STALE_VERSION");
    expect(wonSaleOnboardingFailure({ message: "WON_SALE_SERVICE_ALREADY_RESOLVED detail" }))
      .toBe("WON_SALE_SERVICE_ALREADY_RESOLVED");
    expect(wonSaleOnboardingFailure({ message: `duplicate ${organizationId} private_constraint` }))
      .toBe("WON_SALE_ONBOARDING_COMMAND_FAILED");
  });
});

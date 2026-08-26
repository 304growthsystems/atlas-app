import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ context: vi.fn(), revalidatePath: vi.fn() }));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));
vi.mock("next/cache", () => ({ revalidatePath: mocks.revalidatePath }));

import {
  completeWonSaleServiceHandoffAction,
  linkWonSaleToExistingClientServiceAction,
  recordWonSaleOnboardingDecisionAction,
} from "./won-sale-service-onboarding-actions";

const organizationId = "20000000-0000-4000-8000-000000000001";
const operationId = "30000000-0000-4000-8000-000000000001";
const opportunityKey = `msp1_${"a".repeat(64)}`;
const serviceKey = `msp1_${"b".repeat(64)}`;
const decisionKey = `msp1_${"c".repeat(64)}`;
const playbookKey = `msp1_${"d".repeat(64)}`;
const ownerKey = `msp1_${"e".repeat(64)}`;
const handoffKey = `msp1_${"f".repeat(64)}`;
const clientServiceKey = `msp1_${"1".repeat(64)}`;
const resolutionKey = `msp1_${"2".repeat(64)}`;

function context(data: unknown, error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data: error ? null : data, error });
  mocks.context.mockResolvedValue({ organizationId, supabase: { rpc } });
  return rpc;
}

describe("Won-Sale Service onboarding actions", () => {
  beforeEach(() => vi.clearAllMocks());

  it("records an explicit sold-Service decision through the authoritative RPC", async () => {
    const rpc = context([{
      opportunity_key: opportunityKey,
      decision_key: decisionKey,
      outcome: "services_confirmed",
      sold_service_count: 1,
      replayed: false,
    }]);
    const result = await recordWonSaleOnboardingDecisionAction({
      opportunityKey,
      operationId,
      expectedWonVersion: 4,
      outcome: "services_confirmed",
      soldServiceKeys: [serviceKey],
    });
    expect(rpc).toHaveBeenCalledWith("record_won_sale_onboarding_decision", {
      p_org_id: organizationId,
      p_opportunity_key: opportunityKey,
      p_operation_id: operationId,
      p_expected_won_version: 4,
      p_outcome: "services_confirmed",
      p_sold_service_keys: [serviceKey],
    });
    expect(result).toEqual({
      ok: true,
      decision: {
        opportunityKey,
        outcome: "services_confirmed",
        soldServiceCount: 1,
        replayed: false,
      },
    });
    expect(JSON.stringify(result)).not.toContain(decisionKey);
  });

  it("accepts explicit no-onboarding and rejects ambiguous or extra authority before context", async () => {
    context([{
      opportunity_key: opportunityKey,
      decision_key: decisionKey,
      outcome: "no_onboarding",
      sold_service_count: 0,
      replayed: true,
    }]);
    await expect(recordWonSaleOnboardingDecisionAction({
      opportunityKey,
      operationId,
      expectedWonVersion: 4,
      outcome: "no_onboarding",
      soldServiceKeys: [],
    })).resolves.toMatchObject({ ok: true, decision: { replayed: true } });

    vi.clearAllMocks();
    await expect(recordWonSaleOnboardingDecisionAction({
      opportunityKey,
      operationId,
      expectedWonVersion: 4,
      outcome: "services_confirmed",
      soldServiceKeys: [],
    })).resolves.toEqual({ ok: false, code: "WON_SALE_ONBOARDING_INVALID_INPUT" });
    await expect(recordWonSaleOnboardingDecisionAction({
      opportunityKey,
      operationId,
      expectedWonVersion: 4,
      outcome: "no_onboarding",
      soldServiceKeys: [],
      actorRole: "owner",
    })).resolves.toEqual({ ok: false, code: "WON_SALE_ONBOARDING_INVALID_INPUT" });
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it("starts delivery with exact opaque choices and explicit date", async () => {
    const rpc = context([{
      opportunity_key: opportunityKey,
      service_code: "website_care",
      handoff_key: handoffKey,
      client_service_status: "active",
      obligation_count: 2,
      request_count: 1,
      replayed: false,
    }]);
    const result = await completeWonSaleServiceHandoffAction({
      opportunityKey,
      serviceKey,
      operationId,
      expectedWonVersion: 4,
      playbookKey,
      expectedPlaybookRevision: 5,
      primaryOwnerKey: ownerKey,
      firstDueOn: "2026-09-01",
    });
    expect(rpc).toHaveBeenCalledWith("complete_won_sale_service_handoff", {
      p_org_id: organizationId,
      p_opportunity_key: opportunityKey,
      p_service_key: serviceKey,
      p_operation_id: operationId,
      p_expected_won_version: 4,
      p_playbook_key: playbookKey,
      p_expected_playbook_revision: 5,
      p_primary_owner_key: ownerKey,
      p_first_due_on: "2026-09-01",
    });
    expect(result).toMatchObject({
      ok: true,
      handoff: { serviceCode: "website_care", obligationCount: 2, requestCount: 1 },
    });
    expect(JSON.stringify(result)).not.toContain(handoffKey);
  });

  it("preserves stable stale and replay outcomes while redacting database detail", async () => {
    context(null, { message: "WON_SALE_PLAYBOOK_STALE_VERSION private_table" });
    await expect(completeWonSaleServiceHandoffAction({
      opportunityKey,
      serviceKey,
      operationId,
      expectedWonVersion: 4,
      playbookKey,
      expectedPlaybookRevision: 5,
      primaryOwnerKey: ownerKey,
      firstDueOn: "2026-09-01",
    })).resolves.toEqual({ ok: false, code: "WON_SALE_PLAYBOOK_STALE_VERSION" });

    context([{
      opportunity_key: opportunityKey,
      service_code: "website_care",
      handoff_key: handoffKey,
      client_service_status: "active",
      obligation_count: 2,
      request_count: 1,
      replayed: true,
    }]);
    await expect(completeWonSaleServiceHandoffAction({
      opportunityKey,
      serviceKey,
      operationId,
      expectedWonVersion: 4,
      playbookKey,
      expectedPlaybookRevision: 5,
      primaryOwnerKey: ownerKey,
      firstDueOn: "2026-09-01",
    })).resolves.toMatchObject({ ok: true, handoff: { replayed: true } });
  });

  it("links an exact existing active Service while omitting resolution evidence", async () => {
    const rpc = context([{
      opportunity_key: opportunityKey,
      service_code: "website_care",
      resolution_key: resolutionKey,
      client_service_status: "active",
      replayed: false,
    }]);
    const result = await linkWonSaleToExistingClientServiceAction({
      opportunityKey,
      serviceKey,
      clientServiceKey,
      operationId,
      expectedWonVersion: 4,
    });
    expect(rpc).toHaveBeenCalledWith("link_won_sale_to_existing_client_service", {
      p_org_id: organizationId,
      p_opportunity_key: opportunityKey,
      p_service_key: serviceKey,
      p_client_service_key: clientServiceKey,
      p_operation_id: operationId,
      p_expected_won_version: 4,
    });
    expect(result).toEqual({ ok: true, link: {
      opportunityKey,
      serviceCode: "website_care",
      clientServiceStatus: "active",
      replayed: false,
    } });
    expect(JSON.stringify(result)).not.toContain(resolutionKey);

    vi.clearAllMocks();
    await expect(linkWonSaleToExistingClientServiceAction({
      opportunityKey, serviceKey, clientServiceKey, operationId,
      expectedWonVersion: 4, actorRole: "owner",
    })).resolves.toEqual({ ok: false, code: "WON_SALE_ONBOARDING_INVALID_INPUT" });
    expect(mocks.context).not.toHaveBeenCalled();
  });
});

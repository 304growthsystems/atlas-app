import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: vi.fn() }));

import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError } from "@/lib/query";
import {
  executeApplyPlaybookCommand,
  executePlaybookVersionCommand,
  loadPlaybookApplicationOptions,
  loadServiceDeliveryPlaybooks,
  playbookCommandFailure,
} from "./service-delivery-playbooks";

const organizationId = "20000000-0000-4000-8000-000000000001";
const membershipId = "30000000-0000-4000-8000-000000000001";
const playbookKey = `msp1_${"a".repeat(64)}`;
const clientKey = `msp1_${"b".repeat(64)}`;
const ownerKey = `msp1_${"c".repeat(64)}`;
const applicationKey = `msp1_${"d".repeat(64)}`;
const timestamp = "2028-01-01T00:00:00.000Z";

const obligation = {
  family_code: "monthly_review",
  title: "Monthly performance review",
  instructions: "Review delivery evidence.",
  schedule_type: "monthly",
  first_due_offset_days: 7,
  completion_evidence_required: true,
  responsible_role: "owner",
  display_order: 1,
};

const request = {
  family_code: "brand_assets",
  kind: "asset",
  title: "Provide current brand assets",
  instructions: "Share through the agreed secure channel.",
  channel: "email",
  sensitivity: "restricted",
  first_due_offset_days: 0,
  responsible_role: "owner",
  display_order: 1,
};

const versionRow = (overrides: Record<string, unknown> = {}) => ({
  service_code: "website_care",
  playbook_key: playbookKey,
  playbook_version: 1,
  playbook_state: "draft",
  playbook_revision: 1,
  name: "Website Care Delivery",
  description: "A repeatable operating standard.",
  obligation_templates: [obligation],
  request_templates: [request],
  can_replace: true,
  can_activate: true,
  created_at: timestamp,
  activated_at: null,
  retired_at: null,
  ...overrides,
});

const commandRow = (overrides: Record<string, unknown> = {}) => ({
  service_code: "website_care",
  playbook_key: playbookKey,
  playbook_version: 1,
  playbook_state: "draft",
  playbook_revision: 2,
  name: "Website Care Delivery",
  description: null,
  obligation_template_count: 1,
  request_template_count: 1,
  replayed: false,
  ...overrides,
});

function context(data: unknown, error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data: error ? null : data, error });
  vi.mocked(getCurrentContext).mockResolvedValue({
    organizationId,
    supabase: { rpc },
    membership: { id: membershipId, role: "owner", status: "active" },
  } as never);
  return rpc;
}

describe("Service Delivery Playbook DAL", () => {
  beforeEach(() => vi.clearAllMocks());

  it("loads exact nested DTOs through trusted Organization context", async () => {
    const rpc = context([versionRow()]);
    await expect(loadServiceDeliveryPlaybooks("website_care")).resolves.toEqual([{
      serviceCode: "website_care",
      playbookKey,
      version: 1,
      state: "draft",
      revision: 1,
      name: "Website Care Delivery",
      description: "A repeatable operating standard.",
      obligationTemplates: [{
        familyCode: "monthly_review",
        title: "Monthly performance review",
        instructions: "Review delivery evidence.",
        scheduleType: "monthly",
        firstDueOffsetDays: 7,
        completionEvidenceRequired: true,
        responsibleRole: "owner",
        displayOrder: 1,
      }],
      requestTemplates: [{
        familyCode: "brand_assets",
        kind: "asset",
        title: "Provide current brand assets",
        instructions: "Share through the agreed secure channel.",
        channel: "email",
        sensitivity: "restricted",
        firstDueOffsetDays: 0,
        responsibleRole: "owner",
        displayOrder: 1,
      }],
      canReplace: true,
      canActivate: true,
      createdAt: timestamp,
      activatedAt: null,
      retiredAt: null,
    }]);
    expect(rpc).toHaveBeenCalledWith("get_service_delivery_playbooks", {
      p_org_id: organizationId,
      p_service_code: "website_care",
    });
  });

  it.each([
    versionRow({ hidden_internal_id: membershipId }),
    versionRow({ playbook_key: membershipId }),
    versionRow({ obligation_templates: [{ ...obligation, secret: "private" }] }),
    versionRow({ obligation_templates: [{ ...obligation, title: "<unsafe>" }] }),
    versionRow({ request_templates: [{ ...request, instructions: "Bad\u200bcontrol" }] }),
    versionRow({ description: "api_key=sk_test_1234567890123456" }),
    versionRow({ can_replace: false }),
  ])("contains malformed, expanded, or internally inconsistent rows %#", async (row) => {
    context([row]);
    await expect(loadServiceDeliveryPlaybooks("website_care"))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("rejects malformed routes before resolving authority", async () => {
    await expect(loadServiceDeliveryPlaybooks("Website-Care"))
      .rejects.toBeInstanceOf(ApplicationQueryError);
    expect(getCurrentContext).not.toHaveBeenCalled();
  });

  it("loads application choices as opaque public options", async () => {
    const rpc = context([{
      service_code: "website_care",
      playbook_version: 2,
      playbook_revision: 4,
      eligible_clients: [{ client_key: clientKey, name: "Acme Dental" }],
      eligible_owners: [{ owner_key: ownerKey, display_name: "Pat Owner", role: "owner" }],
    }]);
    await expect(loadPlaybookApplicationOptions("website_care", playbookKey)).resolves.toEqual({
      serviceCode: "website_care",
      version: 2,
      revision: 4,
      clients: [{ clientKey, name: "Acme Dental" }],
      owners: [{ ownerKey, displayName: "Pat Owner", role: "owner" }],
    });
    expect(rpc).toHaveBeenCalledWith("get_service_delivery_playbook_application_options", {
      p_org_id: organizationId,
      p_service_code: "website_care",
      p_playbook_key: playbookKey,
      p_limit: 200,
    });
  });

  it("preserves exact version and application replay evidence without returning application keys", async () => {
    let rpc = context([commandRow({ replayed: true })]);
    await expect(executePlaybookVersionCommand(
      "replace_service_delivery_playbook_draft", { p_service_code: "website_care" },
    )).resolves.toMatchObject({ replayed: true, revision: 2 });
    expect(rpc.mock.calls[0][1]).toMatchObject({ p_org_id: organizationId });

    rpc = context([{
      service_code: "website_care",
      playbook_version: 1,
      application_key: applicationKey,
      client_service_status: "active",
      obligation_count: 1,
      request_count: 1,
      replayed: true,
    }]);
    const result = await executeApplyPlaybookCommand({ p_service_code: "website_care" });
    expect(result).toEqual({
      serviceCode: "website_care", version: 1, clientServiceStatus: "active",
      obligationCount: 1, requestCount: 1, replayed: true,
    });
    expect(JSON.stringify(result)).not.toContain(applicationKey);
  });

  it("maps only stable tokens and redacts unknown database detail", () => {
    expect(playbookCommandFailure({ message: "SERVICE_PLAYBOOK_STALE_VERSION private_table" }))
      .toBe("SERVICE_PLAYBOOK_STALE_VERSION");
    expect(playbookCommandFailure({ message: `duplicate ${membershipId} secret_constraint` }))
      .toBe("SERVICE_PLAYBOOK_COMMAND_FAILED");
  });
});

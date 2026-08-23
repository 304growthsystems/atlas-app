import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ context: vi.fn(), revalidatePath: vi.fn() }));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));
vi.mock("next/cache", () => ({ revalidatePath: mocks.revalidatePath }));

import {
  activateServiceDeliveryPlaybookVersionAction,
  applyServiceDeliveryPlaybookAction,
  createServiceDeliveryPlaybookDraftAction,
  replaceServiceDeliveryPlaybookDraftAction,
} from "./service-delivery-playbook-actions";

const organizationId = "20000000-0000-4000-8000-000000000001";
const operationId = "30000000-0000-4000-8000-000000000001";
const playbookKey = `msp1_${"a".repeat(64)}`;
const clientKey = `msp1_${"b".repeat(64)}`;
const ownerKey = `msp1_${"c".repeat(64)}`;
const applicationKey = `msp1_${"d".repeat(64)}`;

const commandRow = (overrides: Record<string, unknown> = {}) => ({
  service_code: "website_care",
  playbook_key: playbookKey,
  playbook_version: 1,
  playbook_state: "draft",
  playbook_revision: 1,
  name: "Website Care Delivery",
  description: "Standard delivery.",
  obligation_template_count: 0,
  request_template_count: 0,
  replayed: false,
  ...overrides,
});

function context(data: unknown = [commandRow()], error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data: error ? null : data, error });
  mocks.context.mockResolvedValue({ organizationId, supabase: { rpc } });
  return rpc;
}

const obligation = {
  familyCode: "monthly_review",
  title: "Monthly review",
  instructions: null,
  scheduleType: "monthly",
  firstDueOffsetDays: 7,
  completionEvidenceRequired: true,
  responsibleRole: "owner",
  displayOrder: 1,
} as const;

const request = {
  familyCode: "brand_assets",
  kind: "asset",
  title: "Provide brand assets",
  instructions: "Use the agreed secure channel.",
  channel: "email",
  sensitivity: "restricted",
  firstDueOffsetDays: 0,
  responsibleRole: "owner",
  displayOrder: 1,
} as const;

describe("Service Delivery Playbook actions", () => {
  beforeEach(() => vi.clearAllMocks());

  it("normalizes draft text by NFKC and invokes the exact authoritative RPC", async () => {
    const rpc = context();
    await expect(createServiceDeliveryPlaybookDraftAction({
      serviceCode: "website_care",
      operationId,
      name: "  Website \u212B Care  ",
      description: "  Repeatable delivery  ",
    })).resolves.toMatchObject({ ok: true, playbook: { replayed: false } });
    expect(rpc).toHaveBeenCalledWith("create_service_delivery_playbook_draft", {
      p_org_id: organizationId,
      p_service_code: "website_care",
      p_operation_id: operationId,
      p_name: "Website \u00c5 Care",
      p_description: "Repeatable delivery",
    });
  });

  it("counts normalized Unicode code points and rejects extra authority before context", async () => {
    context([commandRow({ name: "\ud83d\ude80".repeat(160) })]);
    await expect(createServiceDeliveryPlaybookDraftAction({
      serviceCode: "website_care", operationId,
      name: "\ud83d\ude80".repeat(160), description: null,
    })).resolves.toMatchObject({ ok: true });

    vi.clearAllMocks();
    await expect(createServiceDeliveryPlaybookDraftAction({
      serviceCode: "website_care", operationId,
      name: "\ud83d\ude80".repeat(161), description: null,
    })).resolves.toEqual({ ok: false, code: "SERVICE_PLAYBOOK_INVALID_INPUT" });
    await expect(createServiceDeliveryPlaybookDraftAction({
      serviceCode: "website_care", operationId,
      name: "Delivery", description: null, actorRole: "owner",
    })).resolves.toEqual({ ok: false, code: "SERVICE_PLAYBOOK_INVALID_INPUT" });
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it("replaces templates with exact snake-case payloads and one shared role", async () => {
    const rpc = context([commandRow({
      playbook_revision: 3,
      obligation_template_count: 1,
      request_template_count: 1,
    })]);
    await expect(replaceServiceDeliveryPlaybookDraftAction({
      serviceCode: "website_care", playbookKey, expectedRevision: 2,
      operationId, name: " Website Care Delivery ", description: null,
      obligationTemplates: [obligation], requestTemplates: [request],
    })).resolves.toMatchObject({ ok: true, playbook: { revision: 3 } });
    expect(rpc).toHaveBeenCalledWith("replace_service_delivery_playbook_draft", {
      p_org_id: organizationId,
      p_service_code: "website_care",
      p_playbook_key: playbookKey,
      p_expected_revision: 2,
      p_operation_id: operationId,
      p_name: "Website Care Delivery",
      p_description: null,
      p_obligation_templates: [{
        family_code: "monthly_review", title: "Monthly review", instructions: null,
        schedule_type: "monthly", first_due_offset_days: 7,
        completion_evidence_required: true, responsible_role: "owner", display_order: 1,
      }],
      p_request_templates: [{
        family_code: "brand_assets", kind: "asset", title: "Provide brand assets",
        instructions: "Use the agreed secure channel.", channel: "email",
        sensitivity: "restricted", first_due_offset_days: 0,
        responsible_role: "owner", display_order: 1,
      }],
    });
  });

  it.each([
    ["blank obligation", [{ ...obligation, title: "  " }], [request]],
    ["duplicate obligation key", [obligation, { ...obligation, displayOrder: 2 }], [request]],
    ["mixed roles", [obligation], [{ ...request, responsibleRole: "administrator" }]],
    ["unsafe format control", [obligation], [{ ...request, instructions: "Bad\u200bcontrol" }]],
    ["credential-like text", [obligation], [{ ...request, instructions: "api_key=sk_test_1234567890123456" }]],
  ])("rejects invalid template contracts without authority: %s", async (_label, obligations, requests) => {
    await expect(replaceServiceDeliveryPlaybookDraftAction({
      serviceCode: "website_care", playbookKey, expectedRevision: 1,
      operationId, name: "Delivery", description: null,
      obligationTemplates: obligations, requestTemplates: requests,
    })).resolves.toEqual({ ok: false, code: "SERVICE_PLAYBOOK_INVALID_INPUT" });
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it("returns stable stale and replay outcomes without exposing database detail", async () => {
    context(null, { message: "SERVICE_PLAYBOOK_STALE_VERSION private_revision_table" });
    await expect(activateServiceDeliveryPlaybookVersionAction({
      serviceCode: "website_care", playbookKey, expectedRevision: 2, operationId,
    })).resolves.toEqual({ ok: false, code: "SERVICE_PLAYBOOK_STALE_VERSION" });

    context([commandRow({ replayed: true })]);
    await expect(activateServiceDeliveryPlaybookVersionAction({
      serviceCode: "website_care", playbookKey, expectedRevision: 2, operationId,
    })).resolves.toMatchObject({ ok: true, playbook: { replayed: true } });
  });

  it("applies only opaque choices and omits the application key from the action result", async () => {
    const rpc = context([{
      service_code: "website_care",
      playbook_version: 1,
      application_key: applicationKey,
      client_service_status: "active",
      obligation_count: 1,
      request_count: 1,
      replayed: false,
    }]);
    const result = await applyServiceDeliveryPlaybookAction({
      serviceCode: "website_care", playbookKey, expectedRevision: 2,
      clientKey, primaryOwnerKey: ownerKey, firstDueOn: "2026-08-30", operationId,
    });
    expect(rpc).toHaveBeenCalledWith("apply_service_delivery_playbook", {
      p_org_id: organizationId,
      p_service_code: "website_care",
      p_playbook_key: playbookKey,
      p_expected_revision: 2,
      p_client_key: clientKey,
      p_primary_owner_key: ownerKey,
      p_first_due_on: "2026-08-30",
      p_operation_id: operationId,
    });
    expect(result).toMatchObject({ ok: true, application: { obligationCount: 1, requestCount: 1 } });
    expect(JSON.stringify(result)).not.toContain(applicationKey);
  });
});

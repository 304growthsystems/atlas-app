import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ context: vi.fn() }));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));

import {
  activateServiceObligationAction,
  createServiceObligationAction,
  retireServiceObligationAction,
  updateServiceObligationAction,
} from "./service-obligation-actions";

const organizationId = "20000000-0000-4000-8000-000000000001";
const clientServiceId = "30000000-0000-4000-8000-000000000001";
const obligationId = "40000000-0000-4000-8000-000000000001";
const membershipId = "50000000-0000-4000-8000-000000000001";
const operationId = "60000000-0000-4000-8000-000000000001";
const row = {
  service_obligation_id: obligationId,
  code: "monthly_site_review",
  title: "Monthly Site Review",
  description: null,
  status: "draft",
  schedule_type: "monthly",
  anchor_on: "2028-01-31",
  created_at: "2028-01-01T00:00:00.000Z",
  updated_at: "2028-01-01T00:00:00.000Z",
  replayed: false,
};

function arrange(data: unknown = [row], error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data, error });
  mocks.context.mockResolvedValue({
    supabase: { rpc }, organizationId,
    membership: { id: membershipId, role: "owner", status: "active" },
  });
  return rpc;
}

describe("Service Obligation Server Actions", () => {
  beforeEach(() => vi.clearAllMocks());

  it("creates a normalized Draft through exactly one RPC", async () => {
    const rpc = arrange();
    await expect(createServiceObligationAction({
      operationId,
      clientServiceId,
      code: "monthly_site_review",
      title: "  Monthly Site Review  ",
      description: "  Review the site.  ",
      scheduleType: "monthly",
      anchorOn: "2028-01-31",
    })).resolves.toMatchObject({
      ok: true,
      serviceObligation: { serviceObligationId: obligationId },
    });
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith("create_service_obligation", {
      p_org_id: organizationId,
      p_operation_id: operationId,
      p_client_service_id: clientServiceId,
      p_code: "monthly_site_review",
      p_title: "Monthly Site Review",
      p_description: "Review the site.",
      p_schedule_type: "monthly",
      p_anchor_on: "2028-01-31",
    });
  });

  it("updates only mutable definition fields through one RPC", async () => {
    const rpc = arrange();
    await updateServiceObligationAction({
      operationId,
      serviceObligationId: obligationId,
      title: "Weekly Review",
      description: null,
      scheduleType: "weekly",
      anchorOn: "2028-02-01",
    });
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith("update_service_obligation", {
      p_org_id: organizationId,
      p_service_obligation_id: obligationId,
      p_operation_id: operationId,
      p_title: "Weekly Review",
      p_description: null,
      p_schedule_type: "weekly",
      p_anchor_on: "2028-02-01",
    });
  });

  it.each([
    [activateServiceObligationAction, "activate_service_obligation"],
    [retireServiceObligationAction, "retire_service_obligation"],
  ] as const)("uses explicit lifecycle RPC %s", async (action, rpcName) => {
    const rpc = arrange();
    await action({ operationId, serviceObligationId: obligationId });
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith(rpcName, {
      p_org_id: organizationId,
      p_service_obligation_id: obligationId,
      p_operation_id: operationId,
    });
  });

  it.each([
    [createServiceObligationAction, {
      operationId, clientServiceId, code: "Bad Code", title: "Title",
      description: null, scheduleType: "monthly", anchorOn: "2028-01-01",
    }],
    [createServiceObligationAction, {
      operationId, clientServiceId, code: "valid", title: "<unsafe>",
      description: null, scheduleType: "monthly", anchorOn: "2028-01-01",
    }],
    [createServiceObligationAction, {
      operationId, clientServiceId, code: "valid", title: "Title",
      description: null, scheduleType: "quarterly", anchorOn: "2028-01-01",
    }],
    [updateServiceObligationAction, {
      operationId, serviceObligationId: obligationId, code: "mutable",
      title: "Title", description: null, scheduleType: "weekly",
      anchorOn: "2028-01-01",
    }],
    [activateServiceObligationAction, {
      operationId, serviceObligationId: obligationId, actorRole: "owner",
    }],
  ] as const)("rejects invalid or authority-expanded input %#", async (action, input) => {
    await expect(action(input)).resolves.toEqual({
      ok: false, code: "SERVICE_OBLIGATION_INVALID_INPUT",
    });
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it("rejects inherited and accessor-bearing browser input", async () => {
    const inherited = Object.assign(Object.create({ role: "owner" }), {
      operationId, serviceObligationId: obligationId,
    });
    await expect(activateServiceObligationAction(inherited)).resolves.toEqual({
      ok: false, code: "SERVICE_OBLIGATION_INVALID_INPUT",
    });
    const accessor = { operationId, serviceObligationId: obligationId };
    Object.defineProperty(accessor, "operationId", {
      enumerable: true, get: () => operationId,
    });
    await expect(retireServiceObligationAction(accessor)).resolves.toEqual({
      ok: false, code: "SERVICE_OBLIGATION_INVALID_INPUT",
    });
  });

  it("preserves operation UUID and exact replay evidence", async () => {
    const rpc = arrange([{ ...row, replayed: true }]);
    await expect(retireServiceObligationAction({
      operationId, serviceObligationId: obligationId,
    })).resolves.toMatchObject({
      ok: true, serviceObligation: { replayed: true },
    });
    expect(rpc.mock.calls[0][1].p_operation_id).toBe(operationId);
  });

  it("returns stable errors while redacting database details", async () => {
    arrange(null, {
      message: "SERVICE_OBLIGATION_OPERATION_CONFLICT: private fingerprint",
    });
    await expect(activateServiceObligationAction({
      operationId, serviceObligationId: obligationId,
    })).resolves.toEqual({
      ok: false, code: "SERVICE_OBLIGATION_OPERATION_CONFLICT",
    });
    arrange(null, { message: "service_obligations_secret_constraint" });
    await expect(retireServiceObligationAction({
      operationId, serviceObligationId: obligationId,
    })).resolves.toEqual({
      ok: false, code: "SERVICE_OBLIGATION_COMMAND_FAILED",
    });
  });
});

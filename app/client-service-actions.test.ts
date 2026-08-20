import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ context: vi.fn() }));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));

import {
  activateClientServiceAction,
  createClientServiceAction,
  createClientServiceFromCatalogAction,
  endClientServiceAction,
  pauseClientServiceAction,
  resumeClientServiceAction,
  setClientServiceOwnerAction,
} from "./client-service-actions";

const organizationId = "20000000-0000-4000-8000-000000000001";
const clientId = "30000000-0000-4000-8000-000000000001";
const clientServiceId = "40000000-0000-4000-8000-000000000001";
const serviceDefinitionId = "50000000-0000-4000-8000-000000000001";
const ownerMembershipId = "60000000-0000-4000-8000-000000000001";
const operationId = "70000000-0000-4000-8000-000000000001";
const row = {
  client_service_id: clientServiceId,
  service_definition_id: serviceDefinitionId,
  status: "draft",
  started_on: null,
  ended_on: null,
  has_primary_owner: false,
  created_at: "2028-01-01T00:00:00.000Z",
  updated_at: "2028-01-01T00:00:00.000Z",
  replayed: false,
};

function arrange(data: unknown = [row], error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data, error });
  mocks.context.mockResolvedValue({
    supabase: { rpc }, organizationId,
    membership: { id: ownerMembershipId, role: "owner", status: "active" },
  });
  return rpc;
}

describe("Client Service Server Actions", () => {
  beforeEach(() => vi.clearAllMocks());

  it("creates a draft with the canonical caller operation UUID", async () => {
    const rpc = arrange();
    await expect(createClientServiceAction({
      operationId, clientId, serviceDefinitionId,
    })).resolves.toMatchObject({
      ok: true,
      clientService: { clientServiceId, status: "draft", replayed: false },
    });
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith("create_client_service", {
      p_org_id: organizationId,
      p_operation_id: operationId,
      p_client_id: clientId,
      p_service_definition_id: serviceDefinitionId,
    });
  });

  it("assigns a catalog Service without accepting or returning its private UUID", async () => {
    const rpc = arrange([{
      service_code: "website_care",
      status: "draft",
      replayed: false,
    }]);
    const result = await createClientServiceFromCatalogAction({
      operationId, clientId, serviceCode: "website_care",
    });
    expect(result).toEqual({
      ok: true,
      clientService: {
        serviceCode: "website_care",
        status: "draft",
        replayed: false,
      },
    });
    expect(rpc).toHaveBeenCalledWith("create_client_service_from_catalog", {
      p_org_id: organizationId,
      p_operation_id: operationId,
      p_client_id: clientId,
      p_service_code: "website_care",
    });
    expect(JSON.stringify(result)).not.toContain(serviceDefinitionId);
  });

  it("sets or unsets only the delivery owner through one RPC", async () => {
    const rpc = arrange();
    await setClientServiceOwnerAction({
      operationId,
      clientServiceId,
      primaryOwnerMembershipId: ownerMembershipId,
    });
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith("set_client_service_owner", {
      p_org_id: organizationId,
      p_client_service_id: clientServiceId,
      p_operation_id: operationId,
      p_primary_owner_membership_id: ownerMembershipId,
    });

    await setClientServiceOwnerAction({
      operationId,
      clientServiceId,
      primaryOwnerMembershipId: null,
    });
    expect(rpc.mock.calls[1][1].p_primary_owner_membership_id).toBeNull();
  });

  it.each([
    [activateClientServiceAction, "activate_client_service"],
    [pauseClientServiceAction, "pause_client_service"],
    [resumeClientServiceAction, "resume_client_service"],
    [endClientServiceAction, "end_client_service"],
  ] as const)("uses the explicit lifecycle RPC %s", async (action, rpcName) => {
    const rpc = arrange();
    await action({ operationId, clientServiceId });
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith(rpcName, {
      p_org_id: organizationId,
      p_client_service_id: clientServiceId,
      p_operation_id: operationId,
    });
  });

  it.each([
    [createClientServiceAction, {
      operationId, clientId, serviceDefinitionId, status: "active",
    }],
    [createClientServiceAction, {
      operationId, clientId, serviceDefinitionId, startedOn: "2028-01-01",
    }],
    [setClientServiceOwnerAction, {
      operationId, clientServiceId, primaryOwnerMembershipId: "BAD",
    }],
    [activateClientServiceAction, {
      operationId, clientServiceId, actorRole: "owner",
    }],
    [pauseClientServiceAction, {
      operationId: "A0000000-0000-4000-8000-000000000001", clientServiceId,
    }],
  ] as const)("rejects invalid or authority-expanded input %#", async (action, input) => {
    await expect(action(input)).resolves.toEqual({
      ok: false, code: "CLIENT_SERVICE_INVALID_INPUT",
    });
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it("rejects non-plain and accessor-bearing browser input", async () => {
    const inherited = Object.assign(Object.create({ role: "owner" }), {
      operationId, clientServiceId,
    });
    await expect(activateClientServiceAction(inherited)).resolves.toEqual({
      ok: false, code: "CLIENT_SERVICE_INVALID_INPUT",
    });
    const accessor = { operationId, clientServiceId };
    Object.defineProperty(accessor, "operationId", {
      enumerable: true, get: () => operationId,
    });
    await expect(activateClientServiceAction(accessor)).resolves.toEqual({
      ok: false, code: "CLIENT_SERVICE_INVALID_INPUT",
    });
  });

  it("preserves exact replay evidence and operation ID", async () => {
    const rpc = arrange([{ ...row, replayed: true }]);
    await expect(endClientServiceAction({
      operationId, clientServiceId,
    })).resolves.toMatchObject({
      ok: true, clientService: { replayed: true },
    });
    expect(rpc.mock.calls[0][1].p_operation_id).toBe(operationId);
  });

  it("contains malformed command results", async () => {
    arrange([{ ...row, client_service_event_id: operationId }]);
    await expect(activateClientServiceAction({
      operationId, clientServiceId,
    })).resolves.toEqual({
      ok: false, code: "CLIENT_SERVICE_COMMAND_FAILED",
    });
  });

  it("returns stable errors and redacts database details", async () => {
    arrange(null, {
      message: "CLIENT_SERVICE_OPERATION_CONFLICT: private fingerprint",
    });
    await expect(resumeClientServiceAction({
      operationId, clientServiceId,
    })).resolves.toEqual({
      ok: false, code: "CLIENT_SERVICE_OPERATION_CONFLICT",
    });

    arrange(null, { message: "client_services_secret_constraint" });
    await expect(pauseClientServiceAction({
      operationId, clientServiceId,
    })).resolves.toEqual({
      ok: false, code: "CLIENT_SERVICE_COMMAND_FAILED",
    });
  });
});

import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ context: vi.fn() }));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));
vi.mock("next/navigation", () => ({ redirect: vi.fn(), notFound: vi.fn() }));

import {
  activateServiceDefinitionAction,
  createServiceDefinitionAction,
  retireServiceDefinitionAction,
  updateServiceDefinitionAction,
} from "./service-definition-actions";

const organizationId = "20000000-0000-4000-8000-000000000001";
const membershipId = "30000000-0000-4000-8000-000000000001";
const serviceDefinitionId = "40000000-0000-4000-8000-000000000001";
const operationId = "50000000-0000-4000-8000-000000000001";
const row = {
  service_definition_id: serviceDefinitionId,
  code: "website_care",
  name: "Website Care",
  description: null,
  status: "draft",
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

describe("Service Definition Server Actions", () => {
  beforeEach(() => vi.clearAllMocks());

  it("creates a draft with the caller operation UUID through one RPC", async () => {
    const rpc = arrange();
    await expect(createServiceDefinitionAction({
      operationId,
      code: "website_care",
      name: "Website Care",
      description: null,
    })).resolves.toMatchObject({
      ok: true,
      serviceDefinition: { serviceDefinitionId, status: "draft" },
    });
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith("create_service_definition", {
      p_org_id: organizationId,
      p_operation_id: operationId,
      p_code: "website_care",
      p_name: "Website Care",
      p_description: null,
    });
  });

  it("safely canonicalizes display text but never changes service code", async () => {
    const rpc = arrange();
    await createServiceDefinitionAction({
      operationId,
      code: "website_care",
      name: "  Website Care  ",
      description: "  Managed support  ",
    });
    expect(rpc).toHaveBeenCalledWith("create_service_definition", expect.objectContaining({
      p_code: "website_care",
      p_name: "Website Care",
      p_description: "Managed support",
    }));
  });

  it("updates only mutable details and does not accept code", async () => {
    const rpc = arrange();
    await updateServiceDefinitionAction({
      operationId,
      serviceDefinitionId,
      name: "Updated Care",
      description: null,
    });
    expect(rpc).toHaveBeenCalledWith("update_service_definition", {
      p_org_id: organizationId,
      p_service_definition_id: serviceDefinitionId,
      p_operation_id: operationId,
      p_name: "Updated Care",
      p_description: null,
    });
    expect(rpc.mock.calls[0][1]).not.toHaveProperty("p_code");
  });

  it.each([
    [activateServiceDefinitionAction, "activate_service_definition"],
    [retireServiceDefinitionAction, "retire_service_definition"],
  ] as const)("uses the explicit lifecycle RPC %s", async (action, rpcName) => {
    const rpc = arrange();
    await action({ operationId, serviceDefinitionId });
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith(rpcName, {
      p_org_id: organizationId,
      p_service_definition_id: serviceDefinitionId,
      p_operation_id: operationId,
    });
  });

  it.each([
    [createServiceDefinitionAction, {
      operationId, code: "Website-Care", name: "Website", description: null,
    }],
    [createServiceDefinitionAction, {
      operationId, code: "website_care", name: "<unsafe>", description: null,
    }],
    [createServiceDefinitionAction, {
      operationId, code: "website_care", name: "Website", description: " ",
    }],
    [updateServiceDefinitionAction, {
      operationId, serviceDefinitionId, code: "replacement",
      name: "Website", description: null,
    }],
    [activateServiceDefinitionAction, {
      operationId, serviceDefinitionId, actorRole: "owner",
    }],
  ] as const)("rejects invalid or authority-expanded input %#", async (action, input) => {
    await expect(action(input)).resolves.toEqual({
      ok: false, code: "SERVICE_DEFINITION_INVALID_INPUT",
    });
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it("rejects non-plain and accessor-bearing browser input", async () => {
    const inherited = Object.assign(Object.create({ role: "owner" }), {
      operationId, serviceDefinitionId,
    });
    await expect(activateServiceDefinitionAction(inherited)).resolves.toEqual({
      ok: false, code: "SERVICE_DEFINITION_INVALID_INPUT",
    });
    const accessor = { operationId, serviceDefinitionId };
    Object.defineProperty(accessor, "operationId", {
      enumerable: true, get: () => operationId,
    });
    await expect(activateServiceDefinitionAction(accessor)).resolves.toEqual({
      ok: false, code: "SERVICE_DEFINITION_INVALID_INPUT",
    });
  });

  it("returns exact replay result without replacing the operation UUID", async () => {
    const rpc = arrange([{ ...row, replayed: true }]);
    await expect(activateServiceDefinitionAction({
      operationId, serviceDefinitionId,
    })).resolves.toMatchObject({
      ok: true, serviceDefinition: { replayed: true },
    });
    expect(rpc.mock.calls[0][1].p_operation_id).toBe(operationId);
  });

  it("contains malformed RPC results", async () => {
    arrange([{ ...row, service_definition_event_id: operationId }]);
    await expect(retireServiceDefinitionAction({
      operationId, serviceDefinitionId,
    })).resolves.toEqual({
      ok: false, code: "SERVICE_DEFINITION_COMMAND_FAILED",
    });
  });

  it("returns only stable failure tokens and redacts database details", async () => {
    arrange(null, {
      message: "SERVICE_DEFINITION_OPERATION_CONFLICT: private fingerprint",
    });
    await expect(activateServiceDefinitionAction({
      operationId, serviceDefinitionId,
    })).resolves.toEqual({
      ok: false, code: "SERVICE_DEFINITION_OPERATION_CONFLICT",
    });

    arrange(null, { message: "service_definitions_secret_constraint" });
    await expect(retireServiceDefinitionAction({
      operationId, serviceDefinitionId,
    })).resolves.toEqual({
      ok: false, code: "SERVICE_DEFINITION_COMMAND_FAILED",
    });
  });
});

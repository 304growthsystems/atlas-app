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
const privateServiceDefinitionId = "40000000-0000-4000-8000-000000000001";
const operationId = "50000000-0000-4000-8000-000000000001";
const serviceCode = "website_care";
const updatedAt = "2028-01-01T00:00:00.000Z";
const row = {
  service_code: serviceCode,
  name: "Website Care",
  description: null,
  status: "draft",
  created_at: updatedAt,
  updated_at: updatedAt,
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

  it("creates a draft without returning its private UUID", async () => {
    const rpc = arrange();
    const result = await createServiceDefinitionAction({
      operationId,
      code: serviceCode,
      name: "Website Care",
      description: null,
    });
    expect(result).toMatchObject({
      ok: true,
      serviceDefinition: { serviceCode, status: "draft" },
    });
    expect(JSON.stringify(result)).not.toContain(privateServiceDefinitionId);
    expect(rpc).toHaveBeenCalledWith("create_service_catalog_entry", {
      p_org_id: organizationId,
      p_operation_id: operationId,
      p_code: serviceCode,
      p_name: "Website Care",
      p_description: null,
    });
  });

  it("safely canonicalizes display text but never changes service code", async () => {
    const rpc = arrange();
    await createServiceDefinitionAction({
      operationId,
      code: serviceCode,
      name: "  Website Care  ",
      description: "  Managed support  ",
    });
    expect(rpc).toHaveBeenCalledWith("create_service_catalog_entry", expect.objectContaining({
      p_code: serviceCode,
      p_name: "Website Care",
      p_description: "Managed support",
    }));
  });

  it("uses normalized Unicode code points for text boundaries", async () => {
    const rpc = arrange();
    const astral = "\u{1F642}";
    await expect(createServiceDefinitionAction({
      operationId,
      code: serviceCode,
      name: astral.repeat(120),
      description: astral.repeat(1000),
    })).resolves.toMatchObject({ ok: true });
    expect(rpc).toHaveBeenCalledTimes(1);

    mocks.context.mockClear();
    await expect(createServiceDefinitionAction({
      operationId,
      code: serviceCode,
      name: astral.repeat(121),
      description: null,
    })).resolves.toEqual({ ok: false, code: "SERVICE_DEFINITION_INVALID_INPUT" });
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it("updates mutable details with the rendered version and no UUID", async () => {
    const rpc = arrange();
    await updateServiceDefinitionAction({
      operationId,
      serviceCode,
      expectedUpdatedAt: updatedAt,
      name: "Updated Care",
      description: null,
    });
    expect(rpc).toHaveBeenCalledWith("update_service_catalog_entry", {
      p_org_id: organizationId,
      p_service_code: serviceCode,
      p_expected_updated_at: updatedAt,
      p_operation_id: operationId,
      p_name: "Updated Care",
      p_description: null,
    });
    expect(rpc.mock.calls[0][1]).not.toHaveProperty("p_service_definition_id");
  });

  it.each([
    [activateServiceDefinitionAction, "activate_service_catalog_entry"],
    [retireServiceDefinitionAction, "retire_service_catalog_entry"],
  ] as const)("uses the stale-safe lifecycle RPC %s", async (action, rpcName) => {
    const rpc = arrange();
    await action({ operationId, serviceCode, expectedUpdatedAt: updatedAt });
    expect(rpc).toHaveBeenCalledWith(rpcName, {
      p_org_id: organizationId,
      p_service_code: serviceCode,
      p_expected_updated_at: updatedAt,
      p_operation_id: operationId,
    });
  });

  it.each([
    [createServiceDefinitionAction, {
      operationId, code: "Website-Care", name: "Website", description: null,
    }],
    [createServiceDefinitionAction, {
      operationId, code: serviceCode, name: "<unsafe>", description: null,
    }],
    [createServiceDefinitionAction, {
      operationId, code: serviceCode, name: "Website", description: " ",
    }],
    [updateServiceDefinitionAction, {
      operationId, serviceCode, expectedUpdatedAt: updatedAt,
      serviceDefinitionId: privateServiceDefinitionId,
      name: "Website", description: null,
    }],
    [activateServiceDefinitionAction, {
      operationId, serviceCode, expectedUpdatedAt: updatedAt, actorRole: "owner",
    }],
    [retireServiceDefinitionAction, {
      operationId, serviceCode, expectedUpdatedAt: "not-a-timestamp",
    }],
  ] as const)("rejects invalid or authority-expanded input %#", async (action, input) => {
    await expect(action(input)).resolves.toEqual({
      ok: false, code: "SERVICE_DEFINITION_INVALID_INPUT",
    });
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it("rejects non-plain and accessor-bearing browser input", async () => {
    const inherited = Object.assign(Object.create({ role: "owner" }), {
      operationId, serviceCode, expectedUpdatedAt: updatedAt,
    });
    await expect(activateServiceDefinitionAction(inherited)).resolves.toEqual({
      ok: false, code: "SERVICE_DEFINITION_INVALID_INPUT",
    });
    const accessor = { operationId, serviceCode, expectedUpdatedAt: updatedAt };
    Object.defineProperty(accessor, "operationId", {
      enumerable: true, get: () => operationId,
    });
    await expect(activateServiceDefinitionAction(accessor)).resolves.toEqual({
      ok: false, code: "SERVICE_DEFINITION_INVALID_INPUT",
    });
  });

  it("returns exact replay evidence without replacing the operation UUID", async () => {
    const rpc = arrange([{ ...row, replayed: true }]);
    await expect(activateServiceDefinitionAction({
      operationId, serviceCode, expectedUpdatedAt: updatedAt,
    })).resolves.toMatchObject({
      ok: true, serviceDefinition: { replayed: true },
    });
    expect(rpc.mock.calls[0][1].p_operation_id).toBe(operationId);
  });

  it("contains malformed RPC results", async () => {
    arrange([{ ...row, service_definition_event_id: operationId }]);
    await expect(retireServiceDefinitionAction({
      operationId, serviceCode, expectedUpdatedAt: updatedAt,
    })).resolves.toEqual({
      ok: false, code: "SERVICE_DEFINITION_COMMAND_FAILED",
    });
  });

  it("returns only stable failure tokens and redacts database details", async () => {
    arrange(null, {
      message: "SERVICE_DEFINITION_OPERATION_CONFLICT: private fingerprint",
    });
    await expect(activateServiceDefinitionAction({
      operationId, serviceCode, expectedUpdatedAt: updatedAt,
    })).resolves.toEqual({
      ok: false, code: "SERVICE_DEFINITION_OPERATION_CONFLICT",
    });

    arrange(null, { message: "service_definitions_secret_constraint" });
    await expect(retireServiceDefinitionAction({
      operationId, serviceCode, expectedUpdatedAt: updatedAt,
    })).resolves.toEqual({
      ok: false, code: "SERVICE_DEFINITION_COMMAND_FAILED",
    });
  });

  it("maps stale state without exposing database detail", async () => {
    arrange(null, { message: "SERVICE_DEFINITION_STALE: private timestamp" });
    await expect(updateServiceDefinitionAction({
      operationId,
      serviceCode,
      expectedUpdatedAt: updatedAt,
      name: "Updated Care",
      description: null,
    })).resolves.toEqual({ ok: false, code: "SERVICE_DEFINITION_STALE" });
  });
});

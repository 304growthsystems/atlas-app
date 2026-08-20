import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: vi.fn() }));
vi.mock("next/navigation", () => ({
  notFound: vi.fn(),
  redirect: vi.fn(),
}));

import { getCurrentContext } from "@/lib/auth";
import {
  executeServiceCatalogCommand,
  executeServiceDefinitionCommand,
  loadServiceCatalog,
  loadServiceDefinitions,
  serviceDefinitionCommandFailure,
} from "./service-definitions";
import { ApplicationQueryError } from "./query";

const organizationId = "20000000-0000-4000-8000-000000000001";
const serviceDefinitionId = "40000000-0000-4000-8000-000000000001";
const membershipId = "30000000-0000-4000-8000-000000000001";
const timestamp = "2028-01-01T00:00:00.000Z";

const serviceRow = (overrides: Record<string, unknown> = {}) => ({
  service_definition_id: serviceDefinitionId,
  code: "website_care",
  name: "Website Care",
  description: "Managed website support",
  status: "active",
  created_at: timestamp,
  updated_at: timestamp,
  can_edit: true,
  can_activate: false,
  can_retire: true,
  ...overrides,
});

const commandRow = (overrides: Record<string, unknown> = {}) => ({
  service_definition_id: serviceDefinitionId,
  code: "website_care",
  name: "Website Care",
  description: null,
  status: "draft",
  created_at: timestamp,
  updated_at: timestamp,
  replayed: false,
  ...overrides,
});

const catalogRow = (overrides: Record<string, unknown> = {}) => ({
  service_code: "website_care",
  name: "Website Care",
  description: "Managed website support",
  status: "active",
  created_at: timestamp,
  updated_at: timestamp,
  can_edit: true,
  can_activate: false,
  can_retire: true,
  ...overrides,
});

const catalogCommandRow = (overrides: Record<string, unknown> = {}) => ({
  service_code: "website_care",
  name: "Website Care",
  description: null,
  status: "draft",
  created_at: timestamp,
  updated_at: timestamp,
  replayed: false,
  ...overrides,
});

function context(data: unknown, error: unknown = null, role = "owner") {
  const rpc = vi.fn().mockResolvedValue({ data, error });
  vi.mocked(getCurrentContext).mockResolvedValue({
    supabase: { rpc },
    organizationId,
    membership: { id: membershipId, role, status: "active" },
  } as never);
  return rpc;
}

describe("Service Definition server-only loader", () => {
  beforeEach(() => vi.clearAllMocks());

  it("uses exactly one RPC with trusted Organization and default bounds", async () => {
    const rpc = context([serviceRow()]);
    await expect(loadServiceDefinitions()).resolves.toEqual([{
      serviceDefinitionId,
      code: "website_care",
      name: "Website Care",
      description: "Managed website support",
      status: "active",
      createdAt: timestamp,
      updatedAt: timestamp,
      canEdit: true,
      canActivate: false,
      canRetire: true,
    }]);
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith("get_service_definitions", {
      p_org_id: organizationId,
      p_status: "active",
      p_limit: 100,
    });
  });

  it.each(["draft", "active", "retired", "all"] as const)(
    "accepts the closed %s status scope",
    async (status) => {
      const rpc = context([]);
      await loadServiceDefinitions(status, 17);
      expect(rpc).toHaveBeenCalledWith("get_service_definitions", {
        p_org_id: organizationId, p_status: status, p_limit: 17,
      });
    },
  );

  it.each([
    ["bad", 100], ["all", 0], ["all", 201], ["all", 1.5],
  ])("rejects invalid scope/bounds before resolving context: %s/%s", async (status, limit) => {
    await expect(loadServiceDefinitions(status as never, limit as number))
      .rejects.toBeInstanceOf(ApplicationQueryError);
    expect(getCurrentContext).not.toHaveBeenCalled();
  });

  it.each([
    { hidden_count: 1 },
    { service_definition_id: "BAD" },
    { code: "Website-Care" },
    { name: "<unsafe>" },
    { description: "" },
    { status: "archived" },
    { created_at: "yesterday" },
    { can_edit: "true" },
  ])("rejects malformed or expanded rows %#", async (override) => {
    context([serviceRow(override)]);
    await expect(loadServiceDefinitions())
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("rejects non-plain, accessor, and non-enumerable payload rows", async () => {
    const inherited = Object.create({ secret: "value" });
    Object.assign(inherited, serviceRow());
    context([inherited]);
    await expect(loadServiceDefinitions())
      .rejects.toBeInstanceOf(ApplicationQueryError);

    const accessor = serviceRow();
    Object.defineProperty(accessor, "name", {
      enumerable: true, get: () => "Website Care",
    });
    context([accessor]);
    await expect(loadServiceDefinitions())
      .rejects.toBeInstanceOf(ApplicationQueryError);

    const hidden = serviceRow();
    Object.defineProperty(hidden, "name", {
      value: "Website Care", enumerable: false,
    });
    context([hidden]);
    await expect(loadServiceDefinitions())
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("rejects database rows outside deterministic catalog order", async () => {
    context([
      serviceRow({ name: "Zulu", code: "zulu" }),
      serviceRow({
        service_definition_id: "40000000-0000-4000-8000-000000000002",
        name: "Alpha", code: "alpha",
      }),
    ]);
    await expect(loadServiceDefinitions())
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("contains an Advertiser denial and raw database detail", async () => {
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => {});
    context(null, {
      message: "NOT_AUTHORIZED: service_definitions_private_constraint",
    }, "advertiser");
    await expect(loadServiceDefinitions())
      .rejects.toEqual(new ApplicationQueryError("service definitions"));
    consoleError.mockRestore();
  });
});

describe("Service Definition command DAL", () => {
  beforeEach(() => vi.clearAllMocks());

  it("adds only trusted Organization context and calls one mutation RPC", async () => {
    const rpc = context([commandRow()]);
    await expect(executeServiceDefinitionCommand(
      "create_service_definition",
      {
        p_operation_id: serviceDefinitionId,
        p_code: "website_care",
        p_name: "Website Care",
        p_description: null,
      },
    )).resolves.toMatchObject({ serviceDefinitionId, replayed: false });
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith("create_service_definition", {
      p_org_id: organizationId,
      p_operation_id: serviceDefinitionId,
      p_code: "website_care",
      p_name: "Website Care",
      p_description: null,
    });
  });

  it("preserves explicit exact replay evidence", async () => {
    context([commandRow({ replayed: true })]);
    await expect(executeServiceDefinitionCommand(
      "activate_service_definition",
      {},
    )).resolves.toMatchObject({ replayed: true });
  });

  it.each([
    [],
    [commandRow(), commandRow()],
    [commandRow({ operation_id: serviceDefinitionId })],
    [commandRow({ replayed: "yes" })],
    [commandRow({ code: "Bad Code" })],
  ] as unknown[])("rejects malformed command results %#", async (data) => {
    context(data);
    await expect(executeServiceDefinitionCommand(
      "retire_service_definition",
      {},
    )).rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it.each([
    "NOT_AUTHORIZED",
    "SERVICE_DEFINITION_NOT_FOUND",
    "SERVICE_DEFINITION_INVALID_INPUT",
    "SERVICE_DEFINITION_CODE_CONFLICT",
    "SERVICE_DEFINITION_OPERATION_CONFLICT",
    "SERVICE_DEFINITION_INVALID_STATE",
    "SERVICE_DEFINITION_NO_CHANGE",
  ] as const)("maps only stable %s command tokens", (token) => {
    expect(serviceDefinitionCommandFailure({
      message: `${token}: private database detail`,
    })).toBe(token);
  });

  it("redacts unknown database failures", () => {
    expect(serviceDefinitionCommandFailure({
      message: "service_definition_operations_secret_constraint",
    })).toBe("SERVICE_DEFINITION_COMMAND_FAILED");
  });
});

describe("browser-safe Service Catalog DAL", () => {
  beforeEach(() => vi.clearAllMocks());

  it("loads the UUID-free role projection from one trusted-context RPC", async () => {
    const rpc = context([catalogRow()]);
    await expect(loadServiceCatalog("all", 25)).resolves.toEqual([{
      serviceCode: "website_care",
      name: "Website Care",
      description: "Managed website support",
      status: "active",
      createdAt: timestamp,
      updatedAt: timestamp,
      canEdit: true,
      canActivate: false,
      canRetire: true,
    }]);
    expect(rpc).toHaveBeenCalledWith("get_service_catalog", {
      p_org_id: organizationId,
      p_status: "all",
      p_limit: 25,
    });
  });

  it("rejects private identifiers or expanded catalog payloads", async () => {
    context([catalogRow({ service_definition_id: serviceDefinitionId })]);
    await expect(loadServiceCatalog()).rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("parses only the UUID-free command snapshot", async () => {
    const rpc = context([catalogCommandRow({ replayed: true })]);
    await expect(executeServiceCatalogCommand(
      "activate_service_catalog_entry",
      { p_service_code: "website_care" },
    )).resolves.toMatchObject({ serviceCode: "website_care", replayed: true });
    expect(rpc).toHaveBeenCalledWith("activate_service_catalog_entry", {
      p_org_id: organizationId,
      p_service_code: "website_care",
    });

    context([catalogCommandRow({ service_definition_id: serviceDefinitionId })]);
    await expect(executeServiceCatalogCommand(
      "retire_service_catalog_entry",
      {},
    )).rejects.toBeInstanceOf(ApplicationQueryError);
  });
});

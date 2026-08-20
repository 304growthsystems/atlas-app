import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: vi.fn() }));

import { getCurrentContext } from "@/lib/auth";
import {
  clientServiceCommandFailure,
  executeCatalogClientServiceAssignment,
  executeClientServiceCommand,
  loadClientService,
  loadClientServiceOwnerOptions,
  loadClientServices,
} from "./client-services";
import { ApplicationQueryError } from "./query";

const organizationId = "20000000-0000-4000-8000-000000000001";
const clientId = "30000000-0000-4000-8000-000000000001";
const clientServiceId = "40000000-0000-4000-8000-000000000001";
const serviceDefinitionId = "50000000-0000-4000-8000-000000000001";
const membershipId = "60000000-0000-4000-8000-000000000001";
const timestamp = "2028-01-01T12:00:00.000Z";

const row = (overrides: Record<string, unknown> = {}) => ({
  client_service_id: clientServiceId,
  service_definition_id: serviceDefinitionId,
  service_code: "website_care",
  service_name: "Website Care",
  status: "active",
  started_on: "2028-01-01",
  ended_on: null,
  primary_owner_display_name: "Atlas Owner",
  has_primary_owner: true,
  primary_owner_inactive: false,
  created_at: timestamp,
  updated_at: timestamp,
  can_assign_owner: true,
  can_activate: false,
  can_pause: true,
  can_resume: false,
  can_end: true,
  ...overrides,
});

describe("catalog Client Service assignment DAL", () => {
  beforeEach(() => vi.clearAllMocks());

  it("parses only the UUID-free assignment result", async () => {
    const rpc = context([{
      service_code: "website_care",
      status: "draft",
      replayed: true,
    }]);
    await expect(executeCatalogClientServiceAssignment({
      p_client_id: clientId,
      p_service_code: "website_care",
    })).resolves.toEqual({
      serviceCode: "website_care",
      status: "draft",
      replayed: true,
    });
    expect(rpc).toHaveBeenCalledWith("create_client_service_from_catalog", {
      p_org_id: organizationId,
      p_client_id: clientId,
      p_service_code: "website_care",
    });
  });

  it("rejects expanded assignment results containing private identity", async () => {
    context([{
      service_code: "website_care",
      status: "draft",
      replayed: false,
      service_definition_id: serviceDefinitionId,
    }]);
    await expect(executeCatalogClientServiceAssignment({}))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });
});

const commandRow = (overrides: Record<string, unknown> = {}) => ({
  client_service_id: clientServiceId,
  service_definition_id: serviceDefinitionId,
  status: "draft",
  started_on: null,
  ended_on: null,
  has_primary_owner: false,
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

describe("Client Service server-only loaders", () => {
  beforeEach(() => vi.clearAllMocks());

  it("loads through exactly one RPC using trusted Organization context", async () => {
    const rpc = context([row()]);
    await expect(loadClientServices(clientId)).resolves.toMatchObject([{
      clientServiceId,
      serviceDefinitionId,
      serviceCode: "website_care",
      status: "active",
      startedOn: "2028-01-01",
      hasPrimaryOwner: true,
      primaryOwnerInactive: false,
      canPause: true,
    }]);
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith("get_client_services", {
      p_org_id: organizationId,
      p_client_id: clientId,
      p_scope: "current",
      p_limit: 100,
    });
  });

  it("loads one parent-bound Client Service without scanning a list", async () => {
    const rpc = context([row()]);
    await expect(loadClientService(clientId, clientServiceId))
      .resolves.toMatchObject({ clientServiceId, serviceName: "Website Care" });
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith("get_client_service", {
      p_org_id: organizationId,
      p_client_id: clientId,
      p_client_service_id: clientServiceId,
    });
  });

  it("coarsens a missing or mismatched exact Client Service to null", async () => {
    context([]);
    await expect(loadClientService(clientId, clientServiceId)).resolves.toBeNull();
  });

  it.each([["bad", clientServiceId], [clientId, "bad"]])(
    "rejects malformed exact read IDs before auth",
    async (parentId, serviceId) => {
      await expect(loadClientService(parentId, serviceId))
        .rejects.toBeInstanceOf(ApplicationQueryError);
      expect(getCurrentContext).not.toHaveBeenCalled();
    },
  );

  it.each(["current", "ended", "all"] as const)(
    "accepts the closed %s scope",
    async (scope) => {
      const rpc = context([]);
      await loadClientServices(clientId, scope, 17);
      expect(rpc).toHaveBeenCalledWith("get_client_services", {
        p_org_id: organizationId,
        p_client_id: clientId,
        p_scope: scope,
        p_limit: 17,
      });
    },
  );

  it.each([
    ["bad-client", "current", 100],
    [clientId, "draft", 100],
    [clientId, "all", 0],
    [clientId, "all", 201],
    [clientId, "all", 1.5],
  ])("rejects invalid input before resolving context %#", async (id, scope, limit) => {
    await expect(loadClientServices(id, scope as never, limit))
      .rejects.toBeInstanceOf(ApplicationQueryError);
    expect(getCurrentContext).not.toHaveBeenCalled();
  });

  it.each([
    { hidden_count: 1 },
    { client_service_id: "BAD" },
    { service_code: "Bad Code" },
    { service_name: "<unsafe>" },
    { status: "waiting_external" },
    { started_on: "01/01/2028" },
    { created_at: "yesterday" },
    { has_primary_owner: "yes" },
    { primary_owner_inactive: "no" },
    { can_pause: "true" },
  ])("rejects malformed or expanded rows %#", async (override) => {
    context([row(override)]);
    await expect(loadClientServices(clientId))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it.each([
    row({ status: "draft", started_on: "2028-01-01", ended_on: null }),
    row({ status: "paused", has_primary_owner: false }),
    row({ status: "ended", ended_on: null }),
    row({ status: "ended", started_on: "2028-02-01", ended_on: "2028-01-01" }),
  ])("rejects impossible lifecycle/date shapes %#", async (badRow) => {
    context([badRow]);
    await expect(loadClientServices(clientId))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("accepts draft-ended and activated-ended historical shapes", async () => {
    context([
      row({
        client_service_id: "40000000-0000-4000-8000-000000000002",
        status: "ended", started_on: null, ended_on: "2028-02-01",
        primary_owner_display_name: null, has_primary_owner: false,
        can_assign_owner: false, can_pause: false, can_end: false,
      }),
      row({
        status: "ended", ended_on: "2028-01-01",
        can_assign_owner: false, can_pause: false, can_end: false,
      }),
    ]);
    await expect(loadClientServices(clientId, "ended"))
      .resolves.toHaveLength(2);
  });

  it("validates inactive-owner and capability semantics", async () => {
    context([row({
      status: "paused",
      primary_owner_inactive: true,
      can_pause: false,
      can_resume: false,
    })]);
    await expect(loadClientServices(clientId)).resolves.toMatchObject([{
      status: "paused", primaryOwnerInactive: true, canResume: false,
    }]);

    context([row({
      status: "paused",
      primary_owner_inactive: true,
      can_pause: false,
      can_resume: true,
    })]);
    await expect(loadClientServices(clientId))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("rejects rows outside the documented deterministic order", async () => {
    context([
      row({ status: "paused", can_pause: false, can_resume: true }),
      row({
        client_service_id: "40000000-0000-4000-8000-000000000002",
        service_name: "Alpha", status: "active",
      }),
    ]);
    await expect(loadClientServices(clientId))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("contains read errors without exposing raw database detail", async () => {
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => {});
    context(null, { message: "private_client_services_constraint" });
    await expect(loadClientServices(clientId))
      .rejects.toEqual(new ApplicationQueryError("client services"));
    consoleError.mockRestore();
  });

  it("loads only exact, eligible, deterministically ordered owner options", async () => {
    const secondMembership = "60000000-0000-4000-8000-000000000002";
    const rpc = context([
      { membership_id: membershipId, display_name: "Alpha", role: "owner" },
      {
        membership_id: secondMembership,
        display_name: "Bravo",
        role: "administrator",
      },
    ]);
    await expect(loadClientServiceOwnerOptions()).resolves.toEqual([
      { membershipId, displayName: "Alpha", role: "owner" },
      {
        membershipId: secondMembership,
        displayName: "Bravo",
        role: "administrator",
      },
    ]);
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith("get_client_service_owner_options", {
      p_org_id: organizationId,
    });
  });

  it.each([
    { membership_id: membershipId, display_name: "Owner", role: "finance" },
    { membership_id: "BAD", display_name: "Owner", role: "owner" },
    { membership_id: membershipId, display_name: "<unsafe>", role: "owner" },
    {
      membership_id: membershipId,
      display_name: "Owner",
      role: "owner",
      email: "private@example.com",
    },
  ])("rejects malformed or expanded owner options %#", async (option) => {
    context([option]);
    await expect(loadClientServiceOwnerOptions())
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });
});

describe("Client Service command DAL", () => {
  beforeEach(() => vi.clearAllMocks());

  it("adds only trusted Organization context and calls one command RPC", async () => {
    const rpc = context([commandRow()]);
    await expect(executeClientServiceCommand("create_client_service", {
      p_operation_id: membershipId,
      p_client_id: clientId,
      p_service_definition_id: serviceDefinitionId,
    })).resolves.toMatchObject({ clientServiceId, replayed: false });
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith("create_client_service", {
      p_org_id: organizationId,
      p_operation_id: membershipId,
      p_client_id: clientId,
      p_service_definition_id: serviceDefinitionId,
    });
  });

  it("preserves explicit replay evidence", async () => {
    context([commandRow({ replayed: true })]);
    await expect(executeClientServiceCommand(
      "activate_client_service", {},
    )).resolves.toMatchObject({ replayed: true });
  });

  it.each([
    [],
    [commandRow(), commandRow()],
    [commandRow({ operation_id: membershipId })],
    [commandRow({ replayed: "yes" })],
    [commandRow({ started_on: "bad" })],
  ] as unknown[])("rejects malformed command results %#", async (data) => {
    context(data);
    await expect(executeClientServiceCommand("end_client_service", {}))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it.each([
    "NOT_AUTHORIZED",
    "CLIENT_SERVICE_NOT_FOUND",
    "CLIENT_SERVICE_INVALID_INPUT",
    "CLIENT_SERVICE_ALREADY_CURRENT",
    "CLIENT_SERVICE_INVALID_STATE",
    "CLIENT_SERVICE_OWNER_INVALID",
    "CLIENT_SERVICE_OWNER_REQUIRED",
    "CLIENT_SERVICE_DEFINITION_INACTIVE",
    "CLIENT_SERVICE_CLIENT_INACTIVE",
    "CLIENT_SERVICE_NO_CHANGE",
    "CLIENT_SERVICE_OPERATION_CONFLICT",
    "ORGANIZATION_TIMEZONE_INVALID",
  ] as const)("maps only stable %s command tokens", (token) => {
    expect(clientServiceCommandFailure({
      message: `${token}: private database detail`,
    })).toBe(token);
  });

  it("redacts unknown database errors", () => {
    expect(clientServiceCommandFailure({
      message: "client_service_operations_secret_constraint",
    })).toBe("CLIENT_SERVICE_COMMAND_FAILED");
  });
});

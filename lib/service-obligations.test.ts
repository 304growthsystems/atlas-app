import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: vi.fn() }));

import { getCurrentContext } from "@/lib/auth";
import {
  executeServiceObligationCommand,
  loadServiceObligation,
  loadServiceObligations,
  serviceObligationCommandFailure,
} from "./service-obligations";
import { ApplicationQueryError } from "./query";

const organizationId = "20000000-0000-4000-8000-000000000001";
const clientServiceId = "30000000-0000-4000-8000-000000000001";
const obligationId = "40000000-0000-4000-8000-000000000001";
const membershipId = "50000000-0000-4000-8000-000000000001";
const timestamp = "2028-01-01T12:00:00.000Z";

const row = (overrides: Record<string, unknown> = {}) => ({
  service_obligation_id: obligationId,
  code: "monthly_site_review",
  title: "Monthly Site Review",
  description: "Review the public website.",
  status: "active",
  schedule_type: "monthly",
  anchor_on: "2028-01-31",
  next_due_on: "2028-02-29",
  created_at: timestamp,
  updated_at: timestamp,
  can_edit: true,
  can_activate: false,
  can_retire: true,
  ...overrides,
});

const commandRow = (overrides: Record<string, unknown> = {}) => {
  const value = row(overrides);
  return {
    service_obligation_id: value.service_obligation_id,
    code: value.code,
    title: value.title,
    description: value.description,
    status: value.status,
    schedule_type: value.schedule_type,
    anchor_on: value.anchor_on,
    created_at: value.created_at,
    updated_at: value.updated_at,
    replayed: overrides.replayed ?? false,
  };
};

function context(data: unknown, error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data, error });
  vi.mocked(getCurrentContext).mockResolvedValue({
    supabase: { rpc }, organizationId,
    membership: { id: membershipId, role: "owner", status: "active" },
  } as never);
  return rpc;
}

describe("Service Obligation server-only loader", () => {
  beforeEach(() => vi.clearAllMocks());

  it("uses exactly one read RPC with trusted Organization context", async () => {
    const rpc = context([row()]);
    await expect(loadServiceObligations(clientServiceId)).resolves.toEqual([{
      serviceObligationId: obligationId,
      code: "monthly_site_review",
      title: "Monthly Site Review",
      description: "Review the public website.",
      status: "active",
      scheduleType: "monthly",
      anchorOn: "2028-01-31",
      nextDueOn: "2028-02-29",
      createdAt: timestamp,
      updatedAt: timestamp,
      canEdit: true,
      canActivate: false,
      canRetire: true,
    }]);
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith("get_service_obligations", {
      p_org_id: organizationId,
      p_client_service_id: clientServiceId,
      p_scope: "current",
      p_limit: 100,
    });
  });

  it("loads one parent-bound Obligation without scanning a list", async () => {
    const rpc = context([row()]);
    await expect(loadServiceObligation(clientServiceId, obligationId))
      .resolves.toMatchObject({
        serviceObligationId: obligationId,
        title: "Monthly Site Review",
      });
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith("get_service_obligation", {
      p_org_id: organizationId,
      p_client_service_id: clientServiceId,
      p_service_obligation_id: obligationId,
    });
  });

  it("coarsens a missing or mismatched exact Obligation to null", async () => {
    context([]);
    await expect(loadServiceObligation(clientServiceId, obligationId))
      .resolves.toBeNull();
  });

  it.each([["bad", obligationId], [clientServiceId, "bad"]])(
    "rejects malformed exact Obligation IDs before auth",
    async (parentId, exactId) => {
      await expect(loadServiceObligation(parentId, exactId))
        .rejects.toBeInstanceOf(ApplicationQueryError);
      expect(getCurrentContext).not.toHaveBeenCalled();
    },
  );

  it.each(["current", "retired", "all"] as const)(
    "accepts only the closed %s scope",
    async (scope) => {
      const rpc = context([]);
      await loadServiceObligations(clientServiceId, scope, 17);
      expect(rpc).toHaveBeenCalledWith("get_service_obligations", {
        p_org_id: organizationId,
        p_client_service_id: clientServiceId,
        p_scope: scope,
        p_limit: 17,
      });
    },
  );

  it.each([
    ["BAD", "current", 100],
    [clientServiceId, "draft", 100],
    [clientServiceId, "all", 0],
    [clientServiceId, "all", 201],
    [clientServiceId, "all", 1.5],
  ])("rejects invalid input before resolving context %#", async (id, scope, limit) => {
    await expect(loadServiceObligations(id, scope as never, limit))
      .rejects.toBeInstanceOf(ApplicationQueryError);
    expect(getCurrentContext).not.toHaveBeenCalled();
  });

  it.each([
    { organization_id: organizationId },
    { service_obligation_id: "BAD" },
    { code: "Monthly Review" },
    { title: "<unsafe>" },
    { description: "bad\ntext" },
    { status: "paused" },
    { schedule_type: "quarterly" },
    { anchor_on: "01/31/2028" },
    { next_due_on: "tomorrow" },
    { created_at: "yesterday" },
    { can_edit: "yes" },
  ])("rejects malformed or expanded rows %#", async (override) => {
    context([row(override)]);
    await expect(loadServiceObligations(clientServiceId))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("requires retired rows to hide due dates and capabilities", async () => {
    context([row({
      status: "retired", next_due_on: null,
      can_edit: false, can_activate: false, can_retire: false,
    })]);
    await expect(loadServiceObligations(clientServiceId, "retired"))
      .resolves.toHaveLength(1);

    context([row({ status: "retired", next_due_on: "2028-02-29" })]);
    await expect(loadServiceObligations(clientServiceId, "retired"))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("requires current rows to expose a due date and one-time to keep anchor", async () => {
    context([row({ next_due_on: null })]);
    await expect(loadServiceObligations(clientServiceId))
      .rejects.toBeInstanceOf(ApplicationQueryError);
    context([row({
      schedule_type: "one_time",
      anchor_on: "2020-01-15",
      next_due_on: "2020-01-16",
    })]);
    await expect(loadServiceObligations(clientServiceId))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("rejects rows outside deterministic status/title/code ordering", async () => {
    context([
      row({ status: "draft", can_activate: true }),
      row({
        service_obligation_id: "40000000-0000-4000-8000-000000000002",
        title: "Alpha", status: "active",
      }),
    ]);
    await expect(loadServiceObligations(clientServiceId))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("contains raw read errors", async () => {
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => {});
    context(null, { message: "private_service_obligations_constraint" });
    await expect(loadServiceObligations(clientServiceId))
      .rejects.toEqual(new ApplicationQueryError("service obligations"));
    consoleError.mockRestore();
  });
});

describe("Service Obligation command DAL", () => {
  beforeEach(() => vi.clearAllMocks());

  it("adds only trusted Organization context and makes one RPC", async () => {
    const rpc = context([commandRow({ status: "draft" })]);
    await expect(executeServiceObligationCommand(
      "create_service_obligation",
      { p_operation_id: membershipId },
    )).resolves.toMatchObject({ serviceObligationId: obligationId });
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith("create_service_obligation", {
      p_org_id: organizationId,
      p_operation_id: membershipId,
    });
  });

  it("preserves explicit replay evidence", async () => {
    context([commandRow({ replayed: true })]);
    await expect(executeServiceObligationCommand(
      "activate_service_obligation", {},
    )).resolves.toMatchObject({ replayed: true });
  });

  it.each([
    [],
    [commandRow(), commandRow()],
    [commandRow({ hidden_id: membershipId })],
    [commandRow({ replayed: "yes" })],
    [commandRow({ anchor_on: "bad" })],
  ] as unknown[])("rejects malformed command results %#", async (data) => {
    context(data);
    await expect(executeServiceObligationCommand(
      "retire_service_obligation", {},
    )).rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it.each([
    "NOT_AUTHORIZED",
    "SERVICE_OBLIGATION_NOT_FOUND",
    "SERVICE_OBLIGATION_INVALID_INPUT",
    "SERVICE_OBLIGATION_CODE_CONFLICT",
    "SERVICE_OBLIGATION_OPERATION_CONFLICT",
    "SERVICE_OBLIGATION_PARENT_INVALID_STATE",
    "SERVICE_OBLIGATION_INVALID_STATE",
    "SERVICE_OBLIGATION_SCHEDULE_IMMUTABLE",
    "SERVICE_OBLIGATION_NO_CHANGE",
    "ORGANIZATION_TIMEZONE_INVALID",
  ] as const)("maps only stable %s tokens", (token) => {
    expect(serviceObligationCommandFailure({
      message: `${token}: private database detail`,
    })).toBe(token);
  });

  it("redacts unknown database errors", () => {
    expect(serviceObligationCommandFailure({
      message: "service_obligation_operations_secret_constraint",
    })).toBe("SERVICE_OBLIGATION_COMMAND_FAILED");
  });
});

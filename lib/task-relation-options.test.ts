import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ context: vi.fn(), rpc: vi.fn() }));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));

import {
  loadTaskRelationOptions,
  taskRelationTypesForRole,
  TaskRelationOptionsError,
} from "@/lib/task-relation-options";

const organizationId = "10000000-0000-4000-8000-000000000001";
const membershipId = "20000000-0000-4000-8000-000000000001";
const relationId = "30000000-0000-4000-8000-000000000001";
const otherRelationId = "30000000-0000-4000-8000-000000000002";

const row = (overrides: Record<string, unknown> = {}) => ({
  relation_type: "campaign",
  relation_id: relationId,
  display_label: "Autumn Atlas",
  secondary_label: "North",
  ...overrides,
});

beforeEach(() => {
  vi.clearAllMocks();
  mocks.context.mockResolvedValue({
    organizationId,
    membership: { id: membershipId, role: "owner" },
    supabase: { rpc: mocks.rpc },
  });
  mocks.rpc.mockResolvedValue({ data: [], error: null });
});

describe("Task relation options loader", () => {
  it("uses trusted context and one exact bounded RPC", async () => {
    mocks.rpc.mockResolvedValue({ data: [row()], error: null });
    await expect(loadTaskRelationOptions("campaign")).resolves.toEqual([{
      relationType: "campaign",
      relationId,
      displayLabel: "Autumn Atlas",
      secondaryLabel: "North",
    }]);
    expect(mocks.context).toHaveBeenCalledTimes(1);
    expect(mocks.rpc).toHaveBeenCalledTimes(1);
    expect(mocks.rpc).toHaveBeenCalledWith("get_task_relation_options", {
      p_org_id: organizationId,
      p_relation_type: "campaign",
      p_limit: 100,
    });
  });

  it.each([0, 201, 1.5, Number.NaN])("rejects limit %s before context", async (limit) => {
    await expect(loadTaskRelationOptions("campaign", limit)).rejects.toBeInstanceOf(TaskRelationOptionsError);
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it("rejects unknown and role-forbidden types before RPC", async () => {
    await expect(loadTaskRelationOptions("website" as never)).rejects.toBeInstanceOf(TaskRelationOptionsError);
    mocks.context.mockResolvedValue({
      organizationId,
      membership: { id: membershipId, role: "designer" },
      supabase: { rpc: mocks.rpc },
    });
    await expect(loadTaskRelationOptions("payment_receipt")).rejects.toBeInstanceOf(TaskRelationOptionsError);
    expect(mocks.rpc).not.toHaveBeenCalled();
  });

  it("projects the exact G3C generic-selector role matrix", () => {
    expect(taskRelationTypesForRole("owner")).toHaveLength(11);
    expect(taskRelationTypesForRole("finance")).toEqual([
      "campaign", "advertiser", "opportunity", "placement", "payment_receipt",
      "client", "client_service",
    ]);
    expect(taskRelationTypesForRole("sales_manager")).not.toContain("payment_receipt");
    expect(taskRelationTypesForRole("sales_manager")).toContain("service_obligation");
    expect(taskRelationTypesForRole("designer")).toContain("printer_submission");
    expect(taskRelationTypesForRole("designer")).not.toContain("client");
    expect(taskRelationTypesForRole("salesperson")).not.toContain("production_package");
    expect(taskRelationTypesForRole("salesperson")).toContain("client_service");
    expect(taskRelationTypesForRole("owner")).not.toContain(
      "service_obligation_occurrence" as never,
    );
    expect(taskRelationTypesForRole("advertiser")).toEqual([]);
  });

  it.each([
    ["extra key", () => ({ ...row(), organization_id: organizationId })],
    ["symbol", () => Object.assign(row(), { [Symbol("secret")]: "x" })],
    ["inherited", () => Object.assign(Object.create({ secret: true }), row())],
    ["accessor", () => {
      const value = row();
      Object.defineProperty(value, "display_label", { enumerable: true, get: () => "Unsafe" });
      return value;
    }],
    ["non-enumerable", () => {
      const value = row();
      Object.defineProperty(value, "display_label", { enumerable: false, value: "Hidden" });
      return value;
    }],
  ])("rejects %s data", async (_label, makeRow) => {
    mocks.rpc.mockResolvedValue({ data: [makeRow()], error: null });
    await expect(loadTaskRelationOptions("campaign")).rejects.toBeInstanceOf(TaskRelationOptionsError);
  });

  it.each([
    ["wrong type", { relation_type: "advertiser" }],
    ["bad UUID", { relation_id: "bad" }],
    ["UUID label", { display_label: relationId }],
    ["unsafe label", { display_label: "<script>" }],
    ["unbounded label", { display_label: "x".repeat(501) }],
    ["internal token", { display_label: "operation_id" }],
  ])("rejects %s", async (_label, overrides) => {
    mocks.rpc.mockResolvedValue({ data: [row(overrides)], error: null });
    await expect(loadTaskRelationOptions("campaign")).rejects.toBeInstanceOf(TaskRelationOptionsError);
  });

  it("rejects duplicate IDs and incorrect deterministic ordering", async () => {
    mocks.rpc.mockResolvedValue({ data: [row(), row()], error: null });
    await expect(loadTaskRelationOptions("campaign")).rejects.toBeInstanceOf(TaskRelationOptionsError);
    mocks.rpc.mockResolvedValue({
      data: [row({ display_label: "Zulu" }), row({ relation_id: otherRelationId, display_label: "Alpha" })],
      error: null,
    });
    await expect(loadTaskRelationOptions("campaign")).rejects.toBeInstanceOf(TaskRelationOptionsError);
  });

  it("accepts null-prototype rows and nullable secondary labels", async () => {
    const value = Object.assign(Object.create(null), row({ secondary_label: null }));
    mocks.rpc.mockResolvedValue({ data: [value], error: null });
    await expect(loadTaskRelationOptions("campaign")).resolves.toHaveLength(1);
  });

  it("redacts context and database errors", async () => {
    mocks.rpc.mockResolvedValue({ data: null, error: { message: "SQLSTATE receipt_id" } });
    const error = await loadTaskRelationOptions("campaign").catch((caught) => caught);
    expect(error).toEqual(new TaskRelationOptionsError());
    expect(String(error)).not.toContain("receipt_id");
  });
});

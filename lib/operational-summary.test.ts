import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: vi.fn() }));

import { getCurrentContext } from "@/lib/auth";
import {
  loadOperationalSummary,
  OperationalSummaryQueryError,
  type OperationalSummaryRawRow,
} from "./operational-summary";

const mockedGetCurrentContext = vi.mocked(getCurrentContext);
const organizationId = "00000000-0000-4000-8000-000000000001";

function row(
  overrides: Partial<OperationalSummaryRawRow> = {},
): OperationalSummaryRawRow {
  return {
    summary_code: "active_campaigns",
    kind: "general",
    display_label: "Active campaigns",
    count: "12",
    ...overrides,
  };
}

function rpcContext(
  data: unknown,
  role = "owner",
  error: unknown = null,
) {
  const rpc = vi.fn().mockResolvedValue({ data, error });
  mockedGetCurrentContext.mockResolvedValue({
    organizationId,
    membership: {
      id: "00000000-0000-4000-8000-000000000010",
      role,
      status: "active",
    },
    supabase: { rpc },
  } as never);
  return rpc;
}

describe("operational summary loader", () => {
  beforeEach(() => mockedGetCurrentContext.mockReset());

  it("uses one RPC call with the trusted selected organization", async () => {
    const rpc = rpcContext([row()]);
    const result = await loadOperationalSummary();

    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith("get_operational_summary", {
      p_org_id: organizationId,
    });
    expect(result).toEqual([
      {
        summaryCode: "active_campaigns",
        kind: "general",
        displayLabel: "Active campaigns",
        count: "12",
        countNumber: 12,
      },
    ]);
  });

  it("keeps bigint-safe values as canonical strings", async () => {
    rpcContext([
      row({
        summary_code: "production_packages_prepared",
        kind: "production",
        display_label: "Production packages prepared",
        count: "9007199254740993",
      }),
    ]);

    const [result] = await loadOperationalSummary();
    expect(result.count).toBe("9007199254740993");
    expect(result.countNumber).toBeNull();
  });

  it.each<[
    string,
    string,
    unknown,
    unknown,
  ]>([
    ["unknown role", "advertiser", [row()], null],
    ["rpc error", "owner", [row()], { code: "42501" }],
    ["not an array", "owner", { bad: true }, null],
    ["unknown code", "owner", [row({ summary_code: "unknown" as never })], null],
    ["unknown kind", "owner", [row({ kind: "unknown" as never })], null],
    ["negative count", "owner", [row({ count: -1 })], null],
    ["noncanonical bigint", "owner", [row({ count: "01" })], null],
    ["unsafe label", "owner", [row({ display_label: "Open https://unsafe" })], null],
    ["duplicate code", "owner", [row(), row()], null],
    ["finance leakage", "finance", [row({ summary_code: "inventory_finalized", kind: "sales" })], null],
    ["salesperson summary rows", "salesperson", [row()], null],
  ])("rejects malformed results: %s", async (_label, role, data, error) => {
    rpcContext(data, role, error);
    await expect(loadOperationalSummary()).rejects.toBeInstanceOf(
      OperationalSummaryQueryError,
    );
  });

  it("rejects accessor-backed rows and inherited keys", async () => {
    const accessor = row();
    Object.defineProperty(accessor, "display_label", {
      enumerable: true,
      get: () => "Active campaigns",
    });
    rpcContext([accessor]);
    await expect(loadOperationalSummary()).rejects.toBeInstanceOf(
      OperationalSummaryQueryError,
    );

    const inherited = Object.assign(Object.create({ hidden: true }), row());
    rpcContext([inherited]);
    await expect(loadOperationalSummary()).rejects.toBeInstanceOf(
      OperationalSummaryQueryError,
    );
  });
});

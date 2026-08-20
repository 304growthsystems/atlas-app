import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));
vi.mock("next/navigation", () => ({
  notFound: vi.fn(() => { throw new Error("NEXT_NOT_FOUND"); }),
  redirect: vi.fn((url: string) => { throw new Error(`NEXT_REDIRECT:${url}`); }),
}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: vi.fn() }));

import { getCurrentContext } from "@/lib/auth";
import { notFound, redirect } from "next/navigation";
import {
  ApplicationQueryError,
  CampaignProductionCloseoutQueryError,
  CampaignProductionPackageQueryError,
  getArtworkAssetIntakeRecovery,
  getArtworkWorkspace,
  loadCampaignProductionPackage,
  loadCampaignProductionCloseout,
  loadCampaignProductionReadiness,
  requireQueryArrayData,
} from "./query";

const organizationId = "organization-1";
const membership = { id: "membership-owner", role: "owner", status: "active" };
const displayRpcName = "get_organization_member_display_names";
const recoveryRpcName = "get_artwork_asset_intake_recovery";
const artworkContextRpcName = "get_artwork_workspace_advertising_context";

type QueryResponse = { data: unknown[] | null; error: unknown };
type RpcResponse = QueryResponse | QueryResponse[];
type QueryRecord = {
  table: string;
  select: string;
  eq: Array<[string, unknown]>;
  in: Array<[string, string[]]>;
  order: Array<[string, unknown]>;
};
type RpcRecord = { functionName: string; args: Record<string, unknown> };

function arrangeSupabase({
  tables = {},
  rpc = {},
}: {
  tables?: Partial<Record<string, QueryResponse>>;
  rpc?: Partial<Record<string, RpcResponse>>;
} = {}) {
  const records: QueryRecord[] = [];
  const rpcRecords: RpcRecord[] = [];
  const tableData: Record<string, QueryResponse> = {
    placements: { data: [{ id: "placement-1", status: "reserved", canceled_at: null, artwork_status: "requested", campaign_id: "campaign-1", campaign_slot_id: "slot-1", advertiser_id: "advertiser-1", opportunity_id: "opportunity-1", assigned_membership_id: "membership-sales" }], error: null },
    campaigns: { data: [{ id: "campaign-1", name: "Spring Mailer", territory: "Ohio", publication_date: "2026-08-15" }], error: null },
    advertisers: { data: [{ id: "advertiser-1", name: "Atlas Dental", category: "Dental" }], error: null },
    opportunities: { data: [{ id: "opportunity-1", assigned_membership_id: "membership-sales-secondary" }], error: null },
    campaign_slots: { data: [{ id: "slot-1", identifier: "Slot 1", side_or_section: "Front" }], error: null },
    artwork_packages: { data: [{ id: "package-1", placement_id: "placement-1", requirement_summary: "Logo", required_asset_count: 1, requested_at: "2026-07-18T10:00:00Z", due_at: "2026-07-20T10:00:00Z", requested_by_membership_id: "membership-owner", current_version_id: "version-1" }], error: null },
    artwork_versions: { data: [{ id: "version-1", artwork_package_id: "package-1", version_number: 1, submission_source: "staff_entered", submitted_at: "2026-07-19T10:00:00Z", submitted_by_membership_id: "membership-designer", notes: null }], error: null },
    artwork_assets: { data: [], error: null },
    organization_memberships: { data: [
      { id: "membership-owner", role: "owner", status: "active" },
      { id: "membership-sales", role: "salesperson", status: "active" },
      { id: "membership-sales-secondary", role: "salesperson", status: "active" },
      { id: "membership-designer", role: "designer", status: "active" },
    ], error: null },
    ...tables,
  };
  const contextPlacements = tableData.placements.data ?? [];
  const contextAdvertiserIds = new Set(contextPlacements.map((row) => String((row as Record<string, unknown>).advertiser_id)));
  const contextOpportunityIds = new Set(contextPlacements.map((row) => String((row as Record<string, unknown>).opportunity_id)));
  const rpcData: Record<string, RpcResponse> = {
    [artworkContextRpcName]: { data: {
      placements: contextPlacements,
      advertisers: (tableData.advertisers.data ?? []).filter((row) => contextAdvertiserIds.has(String((row as Record<string, unknown>).id))),
      opportunities: (tableData.opportunities.data ?? []).filter((row) => contextOpportunityIds.has(String((row as Record<string, unknown>).id))),
    } as unknown as unknown[], error: null },
    [displayRpcName]: { data: [
      { membership_id: "membership-owner", display_name: "Olivia Owner", membership_status: "active" },
      { membership_id: "membership-sales", display_name: "Parker Sales", membership_status: "active" },
      { membership_id: "membership-sales-secondary", display_name: "Sasha Sales", membership_status: "active" },
      { membership_id: "membership-designer", display_name: "Devon Designer", membership_status: "active" },
    ], error: null },
    ...rpc,
  };
  const rpcCallCounts = new Map<string, number>();

  const supabase = {
    from: vi.fn((table: string) => ({
      select: vi.fn((select: string) => {
        if (table === "organization_memberships" && select.includes("profiles(")) {
          throw new Error("organization_memberships has no embedded profiles relationship");
        }
        const record: QueryRecord = { table, select, eq: [], in: [], order: [] };
        records.push(record);
        const chain = {
          eq: vi.fn((column: string, value: unknown) => { record.eq.push([column, value]); return chain; }),
          in: vi.fn((column: string, values: string[]) => { record.in.push([column, values]); return chain; }),
          order: vi.fn((column: string, options: unknown) => { record.order.push([column, options]); return chain; }),
          then: (resolve: (value: QueryResponse) => unknown, reject: (reason?: unknown) => unknown) => Promise.resolve(tableData[table]).then(resolve, reject),
        };
        return chain;
      }),
    })),
    rpc: vi.fn((functionName: string, args: Record<string, unknown>) => {
      rpcRecords.push({ functionName, args });
      const configured = rpcData[functionName];
      const callIndex = rpcCallCounts.get(functionName) ?? 0;
      rpcCallCounts.set(functionName, callIndex + 1);
      return Promise.resolve(
        Array.isArray(configured) ? configured[callIndex] : configured,
      );
    }),
  };

  return { supabase, records, rpcRecords };
}

describe("getArtworkWorkspace", () => {
  it("keeps every table query tenant-scoped and artwork asset selects storage-safe", async () => {
    const { supabase, records } = arrangeSupabase();

    await getArtworkWorkspace({ supabase, organizationId, membership });

    for (const record of records) {
      expect(record.eq).toContainEqual(["organization_id", organizationId]);
    }
    const assetSelect = records.find((record) => record.table === "artwork_assets")?.select ?? "";
    expect(assetSelect).toBe("id,artwork_version_id,asset_role,original_filename,mime_type,byte_size,metadata");
    expect(assetSelect).not.toContain("storage_bucket");
    expect(assetSelect).not.toContain("storage_object_path");
    expect(assetSelect).not.toContain("sha256_checksum");
  });

  it("uses only the narrow attribution RPC and never reads Membership or Profile tables", async () => {
    const { supabase, records, rpcRecords } = arrangeSupabase();

    await getArtworkWorkspace({ supabase, organizationId, membership });

    expect(records.some((record) => record.table === "organization_memberships")).toBe(false);
    expect(records.some((record) => record.table === "profiles")).toBe(false);
    expect(rpcRecords.some((record) => record.functionName === displayRpcName)).toBe(true);
  });

  it("calls the narrow RPC with the trusted organization and deduplicated relationship membership IDs", async () => {
    const { supabase, rpcRecords } = arrangeSupabase({
      tables: {
        organization_memberships: { data: [
          { id: "membership-owner", role: "owner", status: "active" },
          { id: "membership-sales", role: "salesperson", status: "active" },
          { id: "membership-sales-secondary", role: "salesperson", status: "active" },
          { id: "membership-designer", role: "designer", status: "active" },
          { id: "membership-unrelated", role: "finance", status: "active" },
        ], error: null },
      },
    });

    await getArtworkWorkspace({ supabase, organizationId, membership });

    expect(rpcRecords).toEqual([{
      functionName: artworkContextRpcName,
      args: { p_org_id: organizationId },
    }, {
      functionName: displayRpcName,
      args: {
        p_org_id: organizationId,
        p_membership_ids: [
          "membership-sales",
          "membership-sales-secondary",
          "membership-owner",
          "membership-designer",
        ],
      },
    }]);
    expect(rpcRecords[1].args.p_membership_ids).not.toContain("membership-unrelated");
  });

  it("skips membership and display-name RPC calls when no trusted relationship IDs are required", async () => {
    const { supabase, records, rpcRecords } = arrangeSupabase({
      tables: { placements: { data: [], error: null } },
    });

    await getArtworkWorkspace({
      supabase,
      organizationId,
      membership: { id: "", role: "owner", status: "active" },
    });

    expect(records.some((record) => record.table === "organization_memberships")).toBe(false);
    expect(rpcRecords).toEqual([{
      functionName: artworkContextRpcName,
      args: { p_org_id: organizationId },
    }]);
  });

  it("merges RPC names strictly by membership ID and excludes raw identity IDs from the safe view model", async () => {
    const { supabase } = arrangeSupabase({
      rpc: {
        [displayRpcName]: { data: [
          { membership_id: "membership-owner", display_name: "Ada Artist", membership_status: "active" },
          { membership_id: "membership-sales", display_name: "Byron Buyer", membership_status: "active" },
          { membership_id: "membership-designer", display_name: "Dana Designer", membership_status: "active" },
        ], error: null },
      },
    });

    const workspace = await getArtworkWorkspace({ supabase, organizationId, membership });
    const item = workspace.placements[0];

    expect(item.package?.requestedBy).toBe("Ada Artist");
    expect(item.assignee).toBe("Byron Buyer");
    expect(item.package?.currentVersion?.submitter).toBe("Dana Designer");
    const serialized = JSON.stringify(workspace);
    expect(serialized).not.toContain("membership-");
    expect(serialized).not.toContain("user-");
    expect(serialized).not.toContain("profile");
    expect(serialized).not.toContain("email");
  });

  it.each([
    ["UUID", "20000000-0000-4000-8000-000000000001"],
    ["email", "private@example.com"],
    ["internal token", "membership_id secret"],
    ["Storage locator", "artwork-assets/private"],
    ["markup", "<unsafe>"],
  ])("redacts %s-shaped attribution display names", async (_label, displayName) => {
    const { supabase } = arrangeSupabase({
      rpc: {
        [displayRpcName]: { data: [{
          membership_id: "membership-owner",
          display_name: displayName,
          membership_status: "active",
        }], error: null },
      },
    });

    const workspace = await getArtworkWorkspace({ supabase, organizationId, membership });
    expect(workspace.placements[0].package?.requestedBy).toBe("Unavailable member");
    expect(JSON.stringify(workspace)).not.toContain(displayName);
  });

  it.each([
    [{ membership_id: "membership-owner", display_name: 42, membership_status: "active" }],
    [{ membership_id: "membership-owner", display_name: "Owner", membership_status: "unknown" }],
    [{ membership_id: "membership-owner", display_name: "Owner", membership_status: ["active"] }],
    [{ membership_id: "membership-owner", display_name: "Owner", membership_status: "active", user_id: "private" }],
    [{ membership_id: "membership-not-requested", display_name: "Owner", membership_status: "active" }],
  ])("fails closed on malformed or expanded attribution rows %#", async (row) => {
    const { supabase } = arrangeSupabase({
      rpc: { [displayRpcName]: { data: [row], error: null } },
    });

    await expect(getArtworkWorkspace({ supabase, organizationId, membership }))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("uses Former member for inactive membership and Unavailable member for missing RPC rows", async () => {
    const { supabase } = arrangeSupabase({
      tables: {
        placements: { data: [{ id: "placement-1", status: "reserved", canceled_at: null, artwork_status: "requested", campaign_id: "campaign-1", campaign_slot_id: "slot-1", advertiser_id: "advertiser-1", opportunity_id: "opportunity-1", assigned_membership_id: "membership-former" }], error: null },
        organization_memberships: { data: [
          { id: "membership-owner", role: "owner", status: "active" },
          { id: "membership-former", role: "designer", status: "archived" },
          { id: "membership-sales-secondary", role: "salesperson", status: "active" },
          { id: "membership-designer", role: "designer", status: "active" },
        ], error: null },
      },
      rpc: {
        [displayRpcName]: { data: [
          { membership_id: "membership-owner", display_name: "Olivia Owner", membership_status: "active" },
          { membership_id: "membership-former", display_name: "Fran Former", membership_status: "archived" },
          { membership_id: "membership-sales-secondary", display_name: null, membership_status: "active" },
        ], error: null },
      },
    });

    const workspace = await getArtworkWorkspace({ supabase, organizationId, membership });
    const item = workspace.placements[0];

    expect(item.assignee).toBe("Former member");
    expect(item.package?.requestedBy).toBe("Olivia Owner");
    expect(item.package?.currentVersion?.submitter).toBe("Unavailable member");
  });

  it("uses the RPC membership status paired with the display name for fallback decisions", async () => {
    const { supabase } = arrangeSupabase({
      rpc: {
        [displayRpcName]: { data: [
          { membership_id: "membership-sales", display_name: "Parker Sales", membership_status: "archived" },
        ], error: null },
      },
    });

    const workspace = await getArtworkWorkspace({ supabase, organizationId, membership });

    expect(workspace.placements[0].assignee).toBe("Former member");
  });

  it("does not attach an RPC display row to a different membership", async () => {
    const { supabase } = arrangeSupabase({
      rpc: {
        [displayRpcName]: { data: [
          { membership_id: "membership-sales-secondary", display_name: "Wrong Assignee", membership_status: "active" },
        ], error: null },
      },
    });

    const workspace = await getArtworkWorkspace({ supabase, organizationId, membership });

    expect(workspace.placements[0].assignee).toBe("Unavailable member");
  });

  it("removes unused campaign and opportunity fields", async () => {
    const { supabase, records } = arrangeSupabase();

    await getArtworkWorkspace({ supabase, organizationId, membership });

    expect(records.find((record) => record.table === "campaigns")?.select).toBe("id,name,territory,publication_date");
    expect(records.some((record) => record.table === "opportunities")).toBe(false);
  });

  it("propagates ordinary table query failures through the safe query error", async () => {
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);
    const { supabase } = arrangeSupabase({
      tables: { campaigns: { data: null, error: { code: "PGRST", message: "broken" } } },
    });

    await expect(getArtworkWorkspace({ supabase, organizationId, membership }))
      .rejects.toBeInstanceOf(ApplicationQueryError);

    consoleError.mockRestore();
  });

  it("propagates display-name RPC failures rather than silently substituting unavailable names", async () => {
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);
    const { supabase } = arrangeSupabase({
      rpc: { [displayRpcName]: { data: null, error: { code: "PGRST", message: "display RPC failed" } } },
    });

    await expect(getArtworkWorkspace({ supabase, organizationId, membership }))
      .rejects.toMatchObject({
        name: "ApplicationQueryError",
        operation: "artwork workspace member display names",
        message: "APPLICATION_QUERY_FAILED",
      });

    consoleError.mockRestore();
  });
});

function recoveryRow(overrides: Record<string, unknown> = {}) {
  return {
    intake_id: "81000000-0000-4000-8000-000000000001",
    placement_id: "80000000-0000-4000-8000-000000000001",
    intake_status: "reserved",
    asset_role: "front_panel",
    original_filename: "front.png",
    expected_mime_type: "image/png",
    expected_byte_size: 1048576,
    created_at: "2028-01-01T10:00:00Z",
    expires_at: "2099-01-02T10:00:00Z",
    uploaded_at: null,
    created_by_current_membership: true,
    storage_object_present: true,
    can_retry_finalize: true,
    can_abandon: true,
    ...overrides,
  };
}

describe("getArtworkAssetIntakeRecovery", () => {
  it("calls only the recovery RPC with server-side organization and deduplicated batches of at most 500 placement IDs", async () => {
    const placementIds = Array.from(
      { length: 501 },
      (_, index) =>
        `80000000-0000-4000-8000-${String(index + 1).padStart(12, "0")}`,
    );
    const { supabase, records, rpcRecords } = arrangeSupabase({
      rpc: { [recoveryRpcName]: { data: [], error: null } },
    });

    await getArtworkAssetIntakeRecovery(
      supabase,
      "20000000-0000-4000-8000-000000000001",
      [placementIds[0], ...placementIds],
    );

    expect(records).toEqual([]);
    expect(rpcRecords).toEqual([
      {
        functionName: recoveryRpcName,
        args: {
          p_org_id: "20000000-0000-4000-8000-000000000001",
          p_placement_ids: placementIds.slice(0, 500),
        },
      },
      {
        functionName: recoveryRpcName,
        args: {
          p_org_id: "20000000-0000-4000-8000-000000000001",
          p_placement_ids: placementIds.slice(500),
        },
      },
    ]);
  });

  it("submits exactly 500 placement IDs in one complete batch", async () => {
    const placementIds = Array.from(
      { length: 500 },
      (_, index) =>
        `80000000-0000-4000-8000-${String(index + 1).padStart(12, "0")}`,
    );
    const { supabase, rpcRecords } = arrangeSupabase({
      rpc: { [recoveryRpcName]: { data: [], error: null } },
    });

    await getArtworkAssetIntakeRecovery(
      supabase,
      "20000000-0000-4000-8000-000000000001",
      placementIds,
    );

    expect(rpcRecords).toEqual([
      {
        functionName: recoveryRpcName,
        args: {
          p_org_id: "20000000-0000-4000-8000-000000000001",
          p_placement_ids: placementIds,
        },
      },
    ]);
  });

  it("validates safe rows and groups them by placement without returning organization or Storage locators", async () => {
    const uploaded = recoveryRow({
      intake_id: "81000000-0000-4000-8000-000000000002",
      intake_status: "uploaded",
      uploaded_at: "2028-01-01T10:05:00Z",
      can_retry_finalize: false,
      can_abandon: false,
    });
    const { supabase } = arrangeSupabase({
      rpc: {
        [recoveryRpcName]: {
          data: [recoveryRow(), uploaded],
          error: null,
        },
      },
    });

    const grouped = await getArtworkAssetIntakeRecovery(
      supabase,
      "20000000-0000-4000-8000-000000000001",
      ["80000000-0000-4000-8000-000000000001"],
    );

    expect(grouped.get("80000000-0000-4000-8000-000000000001"))
      .toHaveLength(2);
    expect(grouped.get("80000000-0000-4000-8000-000000000001")?.[0])
      .toMatchObject({
        assetRoleLabel: "Front panel",
        expectedByteSizeLabel: "1 MiB",
        reservationState: "active_object_present",
      });
    const serialized = JSON.stringify([...grouped.values()]);
    expect(serialized).not.toContain("20000000-0000-4000-8000-000000000001");
    expect(serialized).not.toContain("storage_bucket");
    expect(serialized).not.toContain("storage_object_path");
  });

  it("returns immediately for empty placement IDs without calling the RPC", async () => {
    const { supabase, rpcRecords } = arrangeSupabase({
      rpc: { [recoveryRpcName]: { data: [], error: null } },
    });

    const grouped = await getArtworkAssetIntakeRecovery(
      supabase,
      "20000000-0000-4000-8000-000000000001",
      [],
    );

    expect(grouped.size).toBe(0);
    expect(rpcRecords).toEqual([]);
  });

  it("batches and merges more than 1,000 globally deduplicated placement IDs", async () => {
    const placementIds = Array.from(
      { length: 1001 },
      (_, index) =>
        `80000000-0000-4000-8000-${String(index + 1).padStart(12, "0")}`,
    );
    const returnedIndexes = [0, 500, 1000];
    const { supabase, rpcRecords } = arrangeSupabase({
      rpc: {
        [recoveryRpcName]: returnedIndexes.map((placementIndex, index) => ({
          data: [recoveryRow({
            intake_id:
              `81000000-0000-4000-8000-${String(index + 1).padStart(12, "0")}`,
            placement_id: placementIds[placementIndex],
          })],
          error: null,
        })),
      },
    });

    const grouped = await getArtworkAssetIntakeRecovery(
      supabase,
      "20000000-0000-4000-8000-000000000001",
      [placementIds[0], ...placementIds],
    );

    expect(rpcRecords.map((record) =>
      (record.args.p_placement_ids as string[]).length)).toEqual([500, 500, 1]);
    expect(grouped.size).toBe(3);
    for (const placementIndex of returnedIndexes) {
      expect(grouped.get(placementIds[placementIndex])).toHaveLength(1);
    }
  });

  it("rejects a returned placement ID that was not submitted", async () => {
    const { supabase } = arrangeSupabase({
      rpc: {
        [recoveryRpcName]: {
          data: [recoveryRow({
            placement_id: "80000000-0000-4000-8000-000000000999",
          })],
          error: null,
        },
      },
    });

    await expect(
      getArtworkAssetIntakeRecovery(
        supabase,
        "20000000-0000-4000-8000-000000000001",
        ["80000000-0000-4000-8000-000000000001"],
      ),
    ).rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("rejects a returned placement ID belonging to a different batch", async () => {
    const placementIds = Array.from(
      { length: 501 },
      (_, index) =>
        `80000000-0000-4000-8000-${String(index + 1).padStart(12, "0")}`,
    );
    const { supabase } = arrangeSupabase({
      rpc: {
        [recoveryRpcName]: [
          {
            data: [recoveryRow({ placement_id: placementIds[500] })],
            error: null,
          },
          { data: [], error: null },
        ],
      },
    });

    await expect(
      getArtworkAssetIntakeRecovery(
        supabase,
        "20000000-0000-4000-8000-000000000001",
        placementIds,
      ),
    ).rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("rejects repeated equivalent rows and duplicate intake IDs within one batch", async () => {
    const row = recoveryRow();
    const { supabase } = arrangeSupabase({
      rpc: {
        [recoveryRpcName]: { data: [row, { ...row }], error: null },
      },
    });

    await expect(
      getArtworkAssetIntakeRecovery(
        supabase,
        "20000000-0000-4000-8000-000000000001",
        ["80000000-0000-4000-8000-000000000001"],
      ),
    ).rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("rejects duplicate intake IDs across batches", async () => {
    const placementIds = Array.from(
      { length: 501 },
      (_, index) =>
        `80000000-0000-4000-8000-${String(index + 1).padStart(12, "0")}`,
    );
    const { supabase } = arrangeSupabase({
      rpc: {
        [recoveryRpcName]: [
          {
            data: [recoveryRow({ placement_id: placementIds[0] })],
            error: null,
          },
          {
            data: [recoveryRow({ placement_id: placementIds[500] })],
            error: null,
          },
        ],
      },
    });

    await expect(
      getArtworkAssetIntakeRecovery(
        supabase,
        "20000000-0000-4000-8000-000000000001",
        placementIds,
      ),
    ).rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it.each([
    [
      "uploaded with retry true",
      {
        intake_status: "uploaded",
        uploaded_at: "2028-01-01T10:05:00Z",
        can_retry_finalize: true,
        can_abandon: false,
      },
    ],
    [
      "uploaded with abandon true",
      {
        intake_status: "uploaded",
        uploaded_at: "2028-01-01T10:05:00Z",
        can_retry_finalize: false,
        can_abandon: true,
      },
    ],
    [
      "uploaded with null uploaded time",
      {
        intake_status: "uploaded",
        uploaded_at: null,
        can_retry_finalize: false,
        can_abandon: false,
      },
    ],
    ["reserved noncreator", { created_by_current_membership: false }],
    ["reserved with abandon false", { can_abandon: false }],
    ["retry with object absent", { storage_object_present: false }],
    ["retry for expired reservation", { expires_at: "2000-01-01T00:00:00Z" }],
    [
      "unsafe integer byte size",
      { expected_byte_size: Number.MAX_SAFE_INTEGER + 1 },
    ],
    ["byte size above the accepted maximum", { expected_byte_size: 104857601 }],
    ["abandoned status", { intake_status: "abandoned" }],
    ["consumed status", { intake_status: "consumed" }],
    ["unknown status", { intake_status: "mystery" }],
  ])("rejects semantically impossible RPC data: %s", async (_label, overrides) => {
    const { supabase } = arrangeSupabase({
      rpc: {
        [recoveryRpcName]: {
          data: [recoveryRow(overrides)],
          error: null,
        },
      },
    });

    await expect(
      getArtworkAssetIntakeRecovery(
        supabase,
        "20000000-0000-4000-8000-000000000001",
        ["80000000-0000-4000-8000-000000000001"],
      ),
    ).rejects.toMatchObject({
      name: "ApplicationQueryError",
      operation: "artwork asset intake recovery",
      message: "APPLICATION_QUERY_FAILED",
    });
  });

  it.each([
    ["informal locale date", { created_at: "January 1, 2028 10:00 AM" }],
    ["timezone-free timestamp", { expires_at: "2028-01-02T10:00:00" }],
    ["invalid calendar date", { expires_at: "2028-02-30T10:00:00Z" }],
    ["trailing junk", { expires_at: "2028-01-02T10:00:00Z junk" }],
    [
      "invalid uploaded timestamp",
      {
        intake_status: "uploaded",
        uploaded_at: "2028-01-01 10:05:00 UTC",
        can_retry_finalize: false,
        can_abandon: false,
      },
    ],
  ])("rejects non-ISO/PostgREST timestamps: %s", async (_label, overrides) => {
    const { supabase } = arrangeSupabase({
      rpc: {
        [recoveryRpcName]: {
          data: [recoveryRow(overrides)],
          error: null,
        },
      },
    });

    await expect(
      getArtworkAssetIntakeRecovery(
        supabase,
        "20000000-0000-4000-8000-000000000001",
        ["80000000-0000-4000-8000-000000000001"],
      ),
    ).rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("rejects the complete query when any batch fails", async () => {
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);
    const placementIds = Array.from(
      { length: 501 },
      (_, index) =>
        `80000000-0000-4000-8000-${String(index + 1).padStart(12, "0")}`,
    );
    const { supabase } = arrangeSupabase({
      rpc: {
        [recoveryRpcName]: [
          {
            data: [recoveryRow({ placement_id: placementIds[0] })],
            error: null,
          },
          {
            data: null,
            error: { code: "PGRST", message: "batch failed" },
          },
        ],
      },
    });

    await expect(
      getArtworkAssetIntakeRecovery(
        supabase,
        "20000000-0000-4000-8000-000000000001",
        placementIds,
      ),
    ).rejects.toBeInstanceOf(ApplicationQueryError);

    consoleError.mockRestore();
  });

  it.each([
    ["not an array", { data: recoveryRow(), error: null }],
    [
      "missing field",
      {
        data: [
          Object.fromEntries(
            Object.entries(recoveryRow()).filter(
              ([key]) => key !== "storage_object_present",
            ),
          ),
        ],
        error: null,
      },
    ],
    [
      "extra secret field",
      {
        data: [recoveryRow({ storage_object_path: "private/path" })],
        error: null,
      },
    ],
    [
      "invalid capability type",
      {
        data: [recoveryRow({ can_retry_finalize: "true" })],
        error: null,
      },
    ],
  ])("fails safely for malformed RPC data: %s", async (_label, response) => {
    const { supabase } = arrangeSupabase({
      rpc: {
        [recoveryRpcName]: response as QueryResponse,
      },
    });

    await expect(
      getArtworkAssetIntakeRecovery(
        supabase,
        "20000000-0000-4000-8000-000000000001",
        ["80000000-0000-4000-8000-000000000001"],
      ),
    ).rejects.toMatchObject({
      name: "ApplicationQueryError",
      operation: "artwork asset intake recovery",
      message: "APPLICATION_QUERY_FAILED",
    });
  });

  it("fails before calling the RPC for a malformed placement locator", async () => {
    const { supabase, rpcRecords } = arrangeSupabase();

    await expect(
      getArtworkAssetIntakeRecovery(
        supabase,
        "20000000-0000-4000-8000-000000000001",
        ["not-a-placement-id"],
      ),
    ).rejects.toBeInstanceOf(ApplicationQueryError);
    expect(rpcRecords).toEqual([]);
  });

  it("maps recovery RPC failures to the safe query error", async () => {
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);
    const { supabase } = arrangeSupabase({
      rpc: {
        [recoveryRpcName]: {
          data: null,
          error: { code: "PGRST", message: "storage.objects leaked detail" },
        },
      },
    });

    await expect(
      getArtworkAssetIntakeRecovery(
        supabase,
        "20000000-0000-4000-8000-000000000001",
        ["80000000-0000-4000-8000-000000000001"],
      ),
    ).rejects.toBeInstanceOf(ApplicationQueryError);

    consoleError.mockRestore();
  });
});

describe("requireQueryArrayData", () => {
  it.each([
    ["empty array", { data: [], error: null }, []],
    ["populated array", { data: [{ id: 1 }], error: null }, [{ id: 1 }]],
  ])("returns a valid top-level array for %s", (_label, response, expected) => {
    expect(requireQueryArrayData("array op", response)).toEqual(expected);
  });

  it.each([
    ["null data", { data: null, error: null }],
    ["primitive data", { data: 1, error: null }],
    ["object data", { data: { id: 1 }, error: null }],
    ["oversized array", { data: Array.from({ length: 2001 }, () => ({})), error: null }],
  ])("rejects malformed top-level RPC data: %s", (_label, response) => {
    expect(() => requireQueryArrayData("array op", response)).toThrow(ApplicationQueryError);
  });

  it.each([
    ["raw Supabase error", { data: null, error: { code: "PGRST", message: "broken" } }],
    ["unknown error", { data: null, error: new Error("boom") }],
  ])("maps RPC failures to the safe query error: %s", (_label, response) => {
    expect(() => requireQueryArrayData("array op", response)).toThrow(ApplicationQueryError);
  });
});

const readinessCampaignId = "a0000000-0000-4000-8000-000000000001";
const readinessOrganizationId = "a0000000-0000-4000-8000-000000000002";
const mockedGetCurrentContext = vi.mocked(getCurrentContext);
const mockedNotFound = vi.mocked(notFound);
const mockedRedirect = vi.mocked(redirect);

function readinessRow(overrides: Record<string, unknown> = {}) {
  return {
    campaign_id: readinessCampaignId,
    campaign_status: "proofing",
    configured_slot_count: 2,
    actual_slot_count: 2,
    eligible_placement_count: 2,
    artwork_ready_placement_count: 2,
    financially_satisfied_placement_count: 2,
    composition_ready: true,
    artwork_ready: true,
    financial_ready: true,
    overall_ready: true,
    evidence_conflict_detected: false,
    blocker_code: null,
    released: false,
    released_at: null,
    ...overrides,
  };
}

function arrangeReadinessLoader({
  data = [readinessRow()],
  error = null,
  role = "owner",
}: {
  data?: unknown;
  error?: unknown;
  role?: string;
} = {}) {
  const from = vi.fn(() => {
    throw new Error("Direct table reads are forbidden for readiness.");
  });
  const rpc = vi.fn((
    _name: string,
    _args: Record<string, unknown>,
  ) => {
    void _name;
    void _args;
    return Promise.resolve({ data, error });
  });
  const supabase = { from, rpc };
  mockedGetCurrentContext.mockResolvedValue({
    supabase,
    organizationId: readinessOrganizationId,
    membership: { id: "trusted-membership", role, status: "active" },
    user: { id: "trusted-user" },
  } as never);
  return { supabase, from, rpc };
}

describe("loadCampaignProductionReadiness", () => {
  beforeEach(() => {
    mockedGetCurrentContext.mockReset();
    mockedNotFound.mockClear();
    mockedRedirect.mockClear();
  });

  it("calls exactly the narrow RPC once with only trusted organization and campaign parameters", async () => {
    const { from, rpc } = arrangeReadinessLoader();

    const model = await loadCampaignProductionReadiness(readinessCampaignId);

    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith("get_campaign_production_readiness", {
      p_org_id: readinessOrganizationId,
      p_campaign_id: readinessCampaignId,
    });
    expect(Object.keys(rpc.mock.calls[0][1])).toEqual([
      "p_org_id",
      "p_campaign_id",
    ]);
    expect(from).not.toHaveBeenCalled();
    expect(model.campaignId).toBe(readinessCampaignId);
  });

  it.each([
    "",
    "campaign-1",
    "A0000000-0000-4000-8000-000000000001",
    "a0000000000040008000000000000001",
    "a0000000-0000-0000-8000-000000000001",
    "a0000000-0000-4000-7000-000000000001",
  ])("rejects non-canonical campaign UUID %j before resolving context", async (campaignId) => {
    await expect(loadCampaignProductionReadiness(campaignId))
      .rejects.toBeInstanceOf(ApplicationQueryError);
    expect(mockedGetCurrentContext).not.toHaveBeenCalled();
  });

  it("uses the trusted membership only for a safe unauthorized redirect and never calls the RPC", async () => {
    const { rpc } = arrangeReadinessLoader({ role: "salesperson" });

    await expect(loadCampaignProductionReadiness(readinessCampaignId))
      .rejects.toThrow("NEXT_REDIRECT:/campaigns?error=unauthorized");

    expect(mockedRedirect).toHaveBeenCalledWith(
      "/campaigns?error=unauthorized",
    );
    expect(rpc).not.toHaveBeenCalled();
  });

  it("preserves safe context redirects without translating or exposing them", async () => {
    const safeRedirect = new Error("NEXT_REDIRECT:/organizations/select");
    mockedGetCurrentContext.mockRejectedValue(safeRedirect);

    await expect(loadCampaignProductionReadiness(readinessCampaignId))
      .rejects.toBe(safeRedirect);
  });

  it("turns the exact safe unavailable row into existing not-found behavior", async () => {
    const { rpc } = arrangeReadinessLoader({
      data: [readinessRow({
        campaign_status: null,
        configured_slot_count: null,
        actual_slot_count: null,
        eligible_placement_count: null,
        artwork_ready_placement_count: null,
        financially_satisfied_placement_count: null,
        composition_ready: false,
        artwork_ready: false,
        financial_ready: false,
        overall_ready: false,
        evidence_conflict_detected: false,
        blocker_code: "campaign_not_available",
        released: false,
        released_at: null,
      })],
    });

    await expect(loadCampaignProductionReadiness(readinessCampaignId))
      .rejects.toThrow("NEXT_NOT_FOUND");
    expect(mockedNotFound).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledTimes(1);
  });

  it("fails closed on RPC errors without exposing the dependency error", async () => {
    arrangeReadinessLoader({
      data: null,
      error: { code: "42501", message: "INTERNAL_AUTHORIZATION_TOKEN" },
    });

    const error = await loadCampaignProductionReadiness(readinessCampaignId)
      .catch((caught: unknown) => caught);

    expect(error).toBeInstanceOf(ApplicationQueryError);
    expect((error as Error).message).toBe("APPLICATION_QUERY_FAILED");
    expect((error as Error).message).not.toContain("INTERNAL_AUTHORIZATION_TOKEN");
  });

  it.each([
    ["null", null],
    ["primitive", "row"],
    ["no rows", []],
    ["multiple rows", [readinessRow(), readinessRow()]],
    ["array row", [[...Object.values(readinessRow())]]],
  ])("rejects %s instead of partially building a model", async (_label, data) => {
    arrangeReadinessLoader({ data });

    await expect(loadCampaignProductionReadiness(readinessCampaignId))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("rejects missing fields, extra fields, accessors, symbols, and inherited enumerable fields", async () => {
    const missing: Record<string, unknown> = readinessRow();
    delete missing.released_at;
    const extra = { ...readinessRow(), production_release_id: "secret" };
    const accessor = readinessRow();
    Object.defineProperty(accessor, "blocker_code", {
      enumerable: true,
      get: () => null,
    });
    const symbol = readinessRow();
    Object.defineProperty(symbol, Symbol("secret"), {
      enumerable: true,
      value: "secret",
    });
    const inherited = Object.assign(
      Object.create({ hidden_financial_reason: "waiver" }),
      readinessRow(),
    );

    for (const row of [missing, extra, accessor, symbol, inherited]) {
      arrangeReadinessLoader({ data: [row] });
      await expect(loadCampaignProductionReadiness(readinessCampaignId))
        .rejects.toBeInstanceOf(ApplicationQueryError);
    }
  });

  it.each([
    ["foreign campaign identity", { campaign_id: readinessOrganizationId }],
    ["malformed campaign enum", { campaign_status: "printing" }],
    ["fractional count", { actual_slot_count: 1.5 }],
    ["negative count", { eligible_placement_count: -1 }],
    ["count over ceiling", { configured_slot_count: 501 }],
    ["invalid boolean", { composition_ready: 1 }],
    ["unknown blocker", { overall_ready: false, blocker_code: "CAMPAIGN_RELEASE_RAW" }],
    ["malformed timestamp", { released: true, released_at: "tomorrow" }],
    ["timestamp without release", { released_at: "2026-08-06T14:30:00Z" }],
    ["release without timestamp", { released: true }],
    ["eligible count over slots", { eligible_placement_count: 3 }],
    ["artwork count over eligible", { artwork_ready_placement_count: 3 }],
    ["financial count over eligible", { financially_satisfied_placement_count: 3 }],
    ["overall ready with blocker", { blocker_code: "financial_unsatisfied" }],
    ["overall ready with false component", { financial_ready: false }],
    ["overall ready with conflict", { evidence_conflict_detected: true }],
  ])("rejects contradictory or malformed result: %s", async (_label, override) => {
    arrangeReadinessLoader({ data: [readinessRow(override)] });

    await expect(loadCampaignProductionReadiness(readinessCampaignId))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("accepts the coarse financial projection without a financial count or conflict leak", async () => {
    arrangeReadinessLoader({
      role: "designer",
      data: [readinessRow({
        financially_satisfied_placement_count: null,
        financial_ready: false,
        overall_ready: false,
        blocker_code: "financial_not_ready",
      })],
    });

    const model = await loadCampaignProductionReadiness(readinessCampaignId);

    expect(model.counts.financiallyReadyPlacements).toBeNull();
    expect(model.blocker.code).toBe("financial_not_ready");
    expect(model.evidenceConflictDetected).toBe(false);
  });

  it.each([
    ["precise blocker", {
      financially_satisfied_placement_count: null,
      financial_ready: false,
      overall_ready: false,
      blocker_code: "financial_conflict",
    }],
    ["financial count", {
      financially_satisfied_placement_count: 0,
      financial_ready: false,
      overall_ready: false,
      blocker_code: "financial_not_ready",
    }],
    ["hidden financial conflict bit", {
      financially_satisfied_placement_count: null,
      financial_ready: false,
      overall_ready: false,
      evidence_conflict_detected: true,
      blocker_code: "financial_not_ready",
    }],
  ])("rejects a Designer projection that leaks %s", async (_label, override) => {
    arrangeReadinessLoader({
      role: "designer",
      data: [readinessRow(override)],
    });

    await expect(loadCampaignProductionReadiness(readinessCampaignId))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("accepts immutable release history with a current post-release status", async () => {
    arrangeReadinessLoader({
      data: [readinessRow({
        campaign_status: "sent_to_printer",
        actual_slot_count: null,
        eligible_placement_count: null,
        artwork_ready_placement_count: null,
        financially_satisfied_placement_count: null,
        composition_ready: false,
        artwork_ready: false,
        financial_ready: false,
        overall_ready: false,
        blocker_code: "wrong_campaign_status",
        released: true,
        released_at: "2026-08-06T14:30:00Z",
      })],
    });

    const model = await loadCampaignProductionReadiness(readinessCampaignId);

    expect(model.campaignStatus).toBe("sent_to_printer");
    expect(model.released.present).toBe(true);
  });
});

const packageCampaignId = "a4000000-0000-4000-8000-000000000001";
const packageOrganizationId = "a4000000-0000-4000-8000-000000000002";

function packageManifest() {
  return {
    campaign: { name: "Atlas", territory: "North", product_type: "Postcard", publication_date: "2028-12-31", print_deadline: "2028-12-15", mailing_quantity: 5000, slot_count: 1 },
    production: { finished_width: "9", finished_height: "12.25", dimension_unit: "in", bleed: "0.125", safe_margin: "0.25", printed_sides: 2, color_mode: "CMYK", minimum_resolution_dpi: 300, stock_substrate: "Gloss", finish_coating: "Aqueous", output_profile: null, preferred_print_method: null, proof_type: null, quantity_tolerance_percent: null, notes: null },
    release: { released_at: "2028-12-10T15:30:00.000000Z" },
    slots: [{ sequence: 1, label: "Front", section: "Front", advertiser_name: "Advertiser", artwork: [{ sequence: 1, role: "front", path: "artwork/slot-001-front/01-front.pdf", media_type: "application/pdf", bytes: 111 }] }],
  };
}

function packageRow(overrides: Record<string, unknown> = {}) {
  const manifest = packageManifest();
  return { campaign_id: packageCampaignId, campaign_status: "ready_for_print", package_present: true, created_at: "2028-12-10T16:00:00Z", manifest_version: "atlas.production-manifest.v1", package_contents_json: manifest, asset_count: 1, total_asset_bytes: "111", package_integrity_verified: true, submission_present: false, submitted_at: null, submission_method: null, printer_name: null, external_reference: null, submitted_by_display_name: null, ...overrides };
}

function arrangePackageLoader(data: unknown = [packageRow()], error: unknown = null, role = "owner") {
  const from = vi.fn(() => { throw new Error("Direct package table reads are forbidden."); });
  const rpc = vi.fn((_name: string, _args: Record<string, unknown>) => {
    void _name;
    void _args;
    return Promise.resolve({ data, error });
  });
  mockedGetCurrentContext.mockResolvedValue({
    supabase: { from, rpc }, organizationId: packageOrganizationId,
    membership: { id: "membership", role, status: "active" }, user: { id: "user" },
  } as never);
  return { from, rpc };
}

describe("loadCampaignProductionPackage", () => {
  beforeEach(() => mockedGetCurrentContext.mockReset());

  it("calls only the exact safe RPC with trusted organization and campaign parameters", async () => {
    const { from, rpc } = arrangePackageLoader();
    const model = await loadCampaignProductionPackage(packageCampaignId);
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith("get_campaign_production_package", {
      p_org_id: packageOrganizationId,
      p_campaign_id: packageCampaignId,
    });
    expect(Object.keys(rpc.mock.calls[0][1])).toEqual(["p_org_id", "p_campaign_id"]);
    expect(from).not.toHaveBeenCalled();
    expect(model.package.totalAssetBytes).toBe("111");
  });

  it.each(["", "campaign", "A4000000-0000-4000-8000-000000000001", "a4000000-0000-0000-8000-000000000001"])(
    "rejects noncanonical Campaign UUID %j before context resolution",
    async (value) => {
      await expect(loadCampaignProductionPackage(value)).rejects.toBeInstanceOf(CampaignProductionPackageQueryError);
      expect(mockedGetCurrentContext).not.toHaveBeenCalled();
    },
  );

  it.each(["finance", "sales_manager", "salesperson", "advertiser"])(
    "fails closed for trusted context role %s without calling the RPC",
    async (role) => {
      const { rpc } = arrangePackageLoader([packageRow()], null, role);
      const error = await loadCampaignProductionPackage(packageCampaignId).catch((caught) => caught);
      expect(error).toMatchObject({ code: "CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED" });
      expect(rpc).not.toHaveBeenCalled();
    },
  );

  it.each([null, "row", {}, [], [packageRow(), packageRow()]])(
    "rejects malformed RPC cardinality/value %j",
    async (data) => {
      arrangePackageLoader(data);
      await expect(loadCampaignProductionPackage(packageCampaignId)).rejects.toMatchObject({ code: "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE" });
    },
  );

  it("maps only stable dependency tokens and hides the raw provider error", async () => {
    arrangePackageLoader(null, { code: "42501", message: "private uuid CAMPAIGN_PRODUCTION_PACKAGE_UNAVAILABLE storage/path" });
    const error = await loadCampaignProductionPackage(packageCampaignId).catch((caught) => caught);
    expect(error).toMatchObject({ code: "CAMPAIGN_PRODUCTION_PACKAGE_UNAVAILABLE", message: "APPLICATION_QUERY_FAILED" });
    expect(String(error)).not.toContain("storage/path");
  });

  it("maps unknown dependency errors to a safe invariant failure", async () => {
    arrangePackageLoader(null, { message: "raw provider internals" });
    await expect(loadCampaignProductionPackage(packageCampaignId)).rejects.toMatchObject({ code: "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE" });
  });

  it("accepts the exact absent package row and preserves nulls", async () => {
    arrangePackageLoader([packageRow({ package_present: false, created_at: null, manifest_version: null, package_contents_json: null, asset_count: null, total_asset_bytes: null, package_integrity_verified: null })]);
    const model = await loadCampaignProductionPackage(packageCampaignId);
    expect(model.package).toEqual({ present: false, createdAt: null, createdAtDisplay: null, manifestVersion: null, assetCount: null, totalAssetBytes: null, manifest: null, integrityVerified: null });
    expect(model.submission.present).toBe(false);
  });

  it("rejects malformed manifests, aggregate mismatches, and digest corruption", async () => {
    const malformed = packageManifest(); malformed.slots[0].artwork[0].path = "storage/private";
    for (const candidate of [
      packageRow({ package_contents_json: malformed }),
      packageRow({ total_asset_bytes: "112" }),
      packageRow({ package_integrity_verified: "true" }),
    ]) {
      arrangePackageLoader([candidate]);
      await expect(loadCampaignProductionPackage(packageCampaignId)).rejects.toMatchObject({ code: "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE" });
    }
  });

  it("rejects sensitive extra fields without partially projecting them", async () => {
    arrangePackageLoader([{ ...packageRow(), storage_path: "secret", production_package_id: "secret" }]);
    await expect(loadCampaignProductionPackage(packageCampaignId)).rejects.toMatchObject({ code: "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE" });
  });
});

describe("loadCampaignProductionCloseout", () => {
  const row = {
    campaign_id: packageCampaignId, campaign_status: "sent_to_printer",
    package_integrity_verified: true, submission_present: true,
    fulfillment_present: false, fulfillment_kind: null, occurred_at: null,
    actual_quantity: null, confirmation_source: null, evidence_reference: null,
    discrepancy_note: null, recorded_by_display_name: null,
    completion_present: false, completed_at: null, completed_by_display_name: null,
    confirmed_placement_count: 1, completed_placement_count: 0,
  };

  it("uses only the selected-Organization safe projection", async () => {
    const { from, rpc } = arrangePackageLoader([row]);
    const result = await loadCampaignProductionCloseout(packageCampaignId);
    expect(rpc).toHaveBeenCalledWith("get_campaign_production_closeout", {
      p_org_id: packageOrganizationId, p_campaign_id: packageCampaignId,
    });
    expect(from).not.toHaveBeenCalled();
    expect(result.fulfillment.present).toBe(false);
  });

  it.each(["sales_manager", "salesperson", "advertiser"])(
    "fails closed for role %s before RPC execution", async (role) => {
      const { rpc } = arrangePackageLoader([row], null, role);
      await expect(loadCampaignProductionCloseout(packageCampaignId))
        .rejects.toBeInstanceOf(CampaignProductionCloseoutQueryError);
      expect(rpc).not.toHaveBeenCalled();
    },
  );

  it("rejects extra internal fields and raw provider errors", async () => {
    arrangePackageLoader([{ ...row, operation_id: "secret" }]);
    await expect(loadCampaignProductionCloseout(packageCampaignId))
      .rejects.toBeInstanceOf(CampaignProductionCloseoutQueryError);
    arrangePackageLoader(null, { message: "storage/path private uuid" });
    const error = await loadCampaignProductionCloseout(packageCampaignId).catch((caught) => caught);
    expect(String(error)).not.toContain("storage/path");
  });
});

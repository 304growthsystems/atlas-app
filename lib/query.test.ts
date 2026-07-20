import { describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

import { ApplicationQueryError, getArtworkWorkspace } from "./query";

const organizationId = "organization-1";
const membership = { id: "membership-owner", role: "owner", status: "active" };
const displayRpcName = "get_organization_member_display_names";

type QueryResponse = { data: unknown[] | null; error: unknown };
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
  rpc?: Partial<Record<string, QueryResponse>>;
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
  const rpcData: Record<string, QueryResponse> = {
    [displayRpcName]: { data: [
      { membership_id: "membership-owner", display_name: "Olivia Owner", membership_status: "active" },
      { membership_id: "membership-sales", display_name: "Parker Sales", membership_status: "active" },
      { membership_id: "membership-sales-secondary", display_name: "Sasha Sales", membership_status: "active" },
      { membership_id: "membership-designer", display_name: "Devon Designer", membership_status: "active" },
    ], error: null },
    ...rpc,
  };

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
      return Promise.resolve(rpcData[functionName]);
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
    expect(assetSelect).toBe("artwork_version_id,asset_role,original_filename,mime_type,byte_size,metadata");
    expect(assetSelect).not.toContain("storage_bucket");
    expect(assetSelect).not.toContain("storage_object_path");
    expect(assetSelect).not.toContain("sha256_checksum");
  });

  it("queries only organization-scoped membership role/status fields and never queries profiles", async () => {
    const { supabase, records } = arrangeSupabase();

    await getArtworkWorkspace({ supabase, organizationId, membership });

    const membershipRecord = records.find((record) => record.table === "organization_memberships");
    expect(membershipRecord?.select).toBe("id,role,status");
    expect(membershipRecord?.eq).toContainEqual(["organization_id", organizationId]);
    expect(membershipRecord?.select).not.toContain("user_id");
    expect(membershipRecord?.select).not.toContain("profiles(");
    expect(membershipRecord?.select).not.toContain("display_name");
    expect(membershipRecord?.select).not.toContain("email");
    expect(records.some((record) => record.table === "profiles")).toBe(false);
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
    expect(rpcRecords[0].args.p_membership_ids).not.toContain("membership-unrelated");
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
    expect(rpcRecords).toEqual([]);
  });

  it("merges RPC names strictly by membership ID and excludes raw identity IDs from the safe view model", async () => {
    const { supabase } = arrangeSupabase({
      rpc: {
        [displayRpcName]: { data: [
          { membership_id: "membership-owner", display_name: "Ada Artist", membership_status: "active" },
          { membership_id: "membership-sales", display_name: "Byron Buyer", membership_status: "active" },
          { membership_id: "membership-designer", display_name: "Dana Designer", membership_status: "active" },
          { membership_id: "membership-not-requested", display_name: "Cross Attached", membership_status: "active" },
        ], error: null },
      },
    });

    const workspace = await getArtworkWorkspace({ supabase, organizationId, membership });
    const item = workspace.placements[0];

    expect(item.package?.requestedBy).toBe("Ada Artist");
    expect(item.assignee).toBe("Byron Buyer");
    expect(item.package?.currentVersion?.submitter).toBe("Dana Designer");
    const serialized = JSON.stringify(workspace);
    expect(serialized).not.toContain("Cross Attached");
    expect(serialized).not.toContain("membership-");
    expect(serialized).not.toContain("user-");
    expect(serialized).not.toContain("profile");
    expect(serialized).not.toContain("email");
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
    expect(records.find((record) => record.table === "opportunities")?.select).toBe("id,assigned_membership_id");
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

  it("propagates membership query failures through the safe query error", async () => {
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);
    const { supabase } = arrangeSupabase({
      tables: { organization_memberships: { data: null, error: { code: "PGRST", message: "membership query failed" } } },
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

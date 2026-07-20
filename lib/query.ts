import "server-only";
import { buildArtworkWorkspace, type ArtworkWorkspaceRawAdvertiser, type ArtworkWorkspaceRawAsset, type ArtworkWorkspaceRawCampaign, type ArtworkWorkspaceRawData, type ArtworkWorkspaceRawMembership, type ArtworkWorkspaceRawOpportunity, type ArtworkWorkspaceRawPackage, type ArtworkWorkspaceRawPlacement, type ArtworkWorkspaceRawSlot, type ArtworkWorkspaceRawVersion } from "@/lib/view-models/artwork";

export class ApplicationQueryError extends Error {
  constructor(public readonly operation: string) { super("APPLICATION_QUERY_FAILED"); this.name = "ApplicationQueryError"; }
}

export function requireQueryData<T>(operation: string, result: { data: T | null; error: unknown }): T {
  if (result.error) {
    const error = result.error as { code?: unknown; message?: unknown };
    console.error("Supabase query failed", { operation, code: error?.code, message: error?.message });
    throw new ApplicationQueryError(operation);
  }
  return result.data as T;
}

type QueryResult<T> = { data: T | null; error: unknown };
interface QueryChain<T> extends PromiseLike<QueryResult<T>> {
  eq(column: string, value: unknown): QueryChain<T>;
  in(column: string, values: string[]): QueryChain<T>;
  order(column: string, options?: { ascending?: boolean }): QueryChain<T>;
}
type QueryTable = { select: <T>(columns: string) => QueryChain<T> };
type QueryClient = {
  from: (table: string) => unknown;
  rpc: unknown;
};

export async function getArtworkWorkspace({ supabase, organizationId, membership }: { supabase: QueryClient; organizationId: string; membership: { id: string; role: string; status?: string } }) {
  const placements = requireQueryData<ArtworkWorkspaceRawPlacement[]>("artwork workspace placements", await queryTable(supabase, "placements").select<ArtworkWorkspaceRawPlacement[]>("id,status,canceled_at,artwork_status,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id").eq("organization_id", organizationId).order("updated_at", { ascending: false }));
  const campaignIds = unique(placements.map((placement) => placement.campaign_id));
  const advertiserIds = unique(placements.map((placement) => placement.advertiser_id));
  const opportunityIds = unique(placements.map((placement) => placement.opportunity_id));
  const slotIds = unique(placements.map((placement) => placement.campaign_slot_id));
  const placementIds = unique(placements.map((placement) => placement.id));

  const [campaigns, advertisers, opportunities, slots, packages] = await Promise.all([
    fetchByIds<ArtworkWorkspaceRawCampaign>(supabase, "campaigns", "id,name,territory,publication_date", organizationId, campaignIds, "name"),
    fetchByIds<ArtworkWorkspaceRawAdvertiser>(supabase, "advertisers", "id,name,category", organizationId, advertiserIds, "name"),
    fetchByIds<ArtworkWorkspaceRawOpportunity>(supabase, "opportunities", "id,assigned_membership_id", organizationId, opportunityIds),
    fetchByIds<ArtworkWorkspaceRawSlot>(supabase, "campaign_slots", "id,identifier,side_or_section", organizationId, slotIds, "identifier"),
    fetchByIds<ArtworkWorkspaceRawPackage>(supabase, "artwork_packages", "id,placement_id,requirement_summary,required_asset_count,requested_at,due_at,requested_by_membership_id,current_version_id", organizationId, placementIds, "due_at", "placement_id"),
  ]);
  const packageIds = unique(packages.map((item) => item.id));
  const versions = await fetchByIds<ArtworkWorkspaceRawVersion>(supabase, "artwork_versions", "id,artwork_package_id,version_number,submission_source,submitted_at,submitted_by_membership_id,notes", organizationId, packageIds, "version_number", "artwork_package_id", false);
  const versionIds = unique(versions.map((version) => version.id));
  const assets = await fetchByIds<ArtworkWorkspaceRawAsset>(supabase, "artwork_assets", "artwork_version_id,asset_role,original_filename,mime_type,byte_size,metadata", organizationId, versionIds, "asset_role", "artwork_version_id");
  const membershipIds = unique([
    ...placements.flatMap((placement: { assigned_membership_id: string | null }) => [placement.assigned_membership_id]),
    ...opportunities.flatMap((opportunity: { assigned_membership_id: string | null }) => [opportunity.assigned_membership_id]),
    ...packages.flatMap((item: { requested_by_membership_id: string | null }) => [item.requested_by_membership_id]),
    ...versions.flatMap((version: { submitted_by_membership_id: string | null }) => [version.submitted_by_membership_id]),
    membership.id,
  ]);
  const membershipRows = await fetchByIds<MembershipPersonRow>(supabase, "organization_memberships", "id,role,status", organizationId, membershipIds);
  const displayRows = membershipIds.length
    ? requireQueryData<MemberDisplayRow[]>(
      "artwork workspace member display names",
      await queryRpc<MemberDisplayRow[]>(supabase, "get_organization_member_display_names", {
        p_org_id: organizationId,
        p_membership_ids: membershipIds,
      }),
    )
    : [];
  const memberships = mergeMembershipDisplayNames(membershipRows, displayRows);

  return buildArtworkWorkspace({ placements, campaigns, advertisers, opportunities, slots, packages, versions, assets, memberships } as ArtworkWorkspaceRawData, membership);
}

type MembershipPersonRow = Omit<ArtworkWorkspaceRawMembership, "display_name">;
type MemberDisplayRow = { membership_id: string; display_name: string | null; membership_status: string };

function mergeMembershipDisplayNames(memberships: MembershipPersonRow[], displayRows: MemberDisplayRow[]): ArtworkWorkspaceRawMembership[] {
  const displayByMembershipId = new Map(displayRows.map((display) => [display.membership_id, display]));
  return memberships.map((membership) => {
    const display = displayByMembershipId.get(membership.id);
    return {
      ...membership,
      status: display?.membership_status ?? membership.status,
      display_name: display?.display_name ?? null,
    };
  });
}

async function fetchByIds<T>(supabase: QueryClient, table: string, select: string, organizationId: string, ids: string[], orderBy = "id", idColumn = "id", ascending = true): Promise<T[]> {
  if (!ids.length) return [];
  return requireQueryData<T[]>(`artwork workspace ${table}`, await queryTable(supabase, table).select<T[]>(select).eq("organization_id", organizationId).in(idColumn, ids).order(orderBy, { ascending }));
}

function queryTable(supabase: QueryClient, table: string): QueryTable {
  return supabase.from(table) as QueryTable;
}

function queryRpc<T>(supabase: QueryClient, functionName: string, args: Record<string, unknown>): PromiseLike<QueryResult<T>> {
  return (supabase as {
    rpc: (name: string, parameters: Record<string, unknown>) => PromiseLike<QueryResult<T>>;
  }).rpc(functionName, args);
}

function unique(values: Array<string | null | undefined>): string[] {
  return [...new Set(values.filter((value): value is string => Boolean(value)))];
}

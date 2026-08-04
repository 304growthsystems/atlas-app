import "server-only";
import { z } from "zod";
import { buildArtworkWorkspace, type ArtworkWorkspaceRawAdvertiser, type ArtworkWorkspaceRawAsset, type ArtworkWorkspaceRawCampaign, type ArtworkWorkspaceRawData, type ArtworkWorkspaceRawMembership, type ArtworkWorkspaceRawOpportunity, type ArtworkWorkspaceRawPackage, type ArtworkWorkspaceRawPlacement, type ArtworkWorkspaceRawSlot, type ArtworkWorkspaceRawVersion } from "@/lib/view-models/artwork";
import {
  ARTWORK_INTAKE_RECOVERY_STATUSES,
  buildArtworkAssetIntakeRecoveryViewModel,
  type ArtworkAssetIntakeRecoveryRawRow,
  type ArtworkAssetIntakeRecoveryViewModel,
} from "@/lib/view-models/artwork-intake-recovery";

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

export function requireQueryArrayData(operation: string, result: { data: unknown; error: unknown }, maxRows = 2000): unknown[] {
  if (result.error) {
    const error = result.error as { code?: unknown; message?: unknown };
    console.error("Supabase query failed", { operation, code: error?.code, message: error?.message });
    throw new ApplicationQueryError(operation);
  }

  if (!Array.isArray(result.data) || result.data.length > maxRows) {
    throw new ApplicationQueryError(operation);
  }

  return result.data;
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
  const assets = await fetchByIds<ArtworkWorkspaceRawAsset>(supabase, "artwork_assets", "id,artwork_version_id,asset_role,original_filename,mime_type,byte_size,metadata", organizationId, versionIds, "asset_role", "artwork_version_id");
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

export async function getArtworkAssetIntakeRecovery(
  supabase: QueryClient,
  organizationId: string,
  placementIds: string[],
): Promise<Map<string, ArtworkAssetIntakeRecoveryViewModel[]>> {
  const normalizedPlacementIds = unique(placementIds);
  if (!normalizedPlacementIds.every(isUuid)) {
    throw new ApplicationQueryError("artwork asset intake recovery");
  }
  if (normalizedPlacementIds.length === 0) {
    return new Map();
  }

  const validationStartedAt = Date.now();
  const placementBatches = chunk(normalizedPlacementIds, 500);
  const batchData = await Promise.all(
    placementBatches.map(async (placementBatch) => ({
      placementBatch,
      data: requireQueryData<unknown>(
        "artwork asset intake recovery",
        await queryRpc<unknown>(
          supabase,
          "get_artwork_asset_intake_recovery",
          {
            p_org_id: organizationId,
            p_placement_ids: placementBatch,
          },
        ),
      ),
    })),
  );

  const validatedRows: ArtworkAssetIntakeRecoveryRawRow[] = [];
  const intakeIds = new Set<string>();

  for (const { placementBatch, data } of batchData) {
    if (!Array.isArray(data)) {
      throw new ApplicationQueryError("artwork asset intake recovery");
    }

    const submittedPlacementIds = new Set(placementBatch);
    for (const value of data) {
      if (
        !isArtworkIntakeRecoveryRow(value, validationStartedAt)
        || !submittedPlacementIds.has(value.placement_id)
        || intakeIds.has(value.intake_id)
      ) {
        throw new ApplicationQueryError("artwork asset intake recovery");
      }
      intakeIds.add(value.intake_id);
      validatedRows.push(value);
    }
  }

  return validatedRows.reduce((grouped, rawRow) => {
    const row = buildArtworkAssetIntakeRecoveryViewModel(rawRow);
    grouped.set(row.placementId, [
      ...(grouped.get(row.placementId) ?? []),
      row,
    ]);
    return grouped;
  }, new Map<string, ArtworkAssetIntakeRecoveryViewModel[]>());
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

function chunk<T>(values: T[], size: number): T[][] {
  const chunks: T[][] = [];
  for (let index = 0; index < values.length; index += size) {
    chunks.push(values.slice(index, index + size));
  }
  return chunks;
}

const UUID_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const ARTWORK_INTAKE_MIME_TYPES = new Set([
  "image/png",
  "image/jpeg",
  "image/webp",
  "image/svg+xml",
  "application/pdf",
]);
const POSTGREST_TIMESTAMP_SCHEMA = z.iso.datetime({ offset: true });

function isUuid(value: string): boolean {
  return UUID_PATTERN.test(value);
}

function isDateTime(value: unknown): value is string {
  return typeof value === "string"
    && POSTGREST_TIMESTAMP_SCHEMA.safeParse(value).success;
}

function isArtworkIntakeRecoveryRow(
  value: unknown,
  validationStartedAt: number,
): value is ArtworkAssetIntakeRecoveryRawRow {
  if (!value || typeof value !== "object" || Array.isArray(value)) return false;
  const row = value as Record<string, unknown>;
  const exactKeys = [
    "intake_id",
    "placement_id",
    "intake_status",
    "asset_role",
    "original_filename",
    "expected_mime_type",
    "expected_byte_size",
    "created_at",
    "expires_at",
    "uploaded_at",
    "created_by_current_membership",
    "storage_object_present",
    "can_retry_finalize",
    "can_abandon",
  ];

  if (
    Object.keys(row).length !== exactKeys.length
    || !exactKeys.every((key) => Object.hasOwn(row, key))
  ) {
    return false;
  }

  const statusIsValid =
    typeof row.intake_status === "string"
    && (ARTWORK_INTAKE_RECOVERY_STATUSES as readonly string[])
      .includes(row.intake_status);
  const uploadedAtIsValid =
    row.uploaded_at === null || isDateTime(row.uploaded_at);
  const isUploaded = row.intake_status === "uploaded";
  const isReserved = row.intake_status === "reserved";
  const uploadedSemanticsAreValid =
    !isUploaded
    || (
      row.uploaded_at !== null
      && row.can_retry_finalize === false
      && row.can_abandon === false
    );
  const reservedSemanticsAreValid =
    !isReserved
    || (
      row.uploaded_at === null
      && row.created_by_current_membership === true
      && row.can_abandon === true
    );
  const retrySemanticsAreValid =
    row.can_retry_finalize !== true
    || (
      isReserved
      && row.created_by_current_membership === true
      && row.storage_object_present === true
      && row.can_abandon === true
      && isDateTime(row.expires_at)
      && Date.parse(row.expires_at) > validationStartedAt
    );
  const abandonSemanticsAreValid =
    row.can_abandon !== true
    || (isReserved && row.created_by_current_membership === true);

  return isUuid(String(row.intake_id))
    && isUuid(String(row.placement_id))
    && statusIsValid
    && typeof row.asset_role === "string"
    && /^[a-z][a-z0-9_]{0,79}$/.test(row.asset_role)
    && typeof row.original_filename === "string"
    && row.original_filename.trim().length > 0
    && row.original_filename.length <= 255
    && !row.original_filename.includes("/")
    && !row.original_filename.includes("\\")
    && typeof row.expected_mime_type === "string"
    && ARTWORK_INTAKE_MIME_TYPES.has(row.expected_mime_type)
    && typeof row.expected_byte_size === "number"
    && Number.isSafeInteger(row.expected_byte_size)
    && row.expected_byte_size >= 1
    && row.expected_byte_size <= 104857600
    && isDateTime(row.created_at)
    && isDateTime(row.expires_at)
    && uploadedAtIsValid
    && typeof row.created_by_current_membership === "boolean"
    && typeof row.storage_object_present === "boolean"
    && typeof row.can_retry_finalize === "boolean"
    && typeof row.can_abandon === "boolean"
    && uploadedSemanticsAreValid
    && reservedSemanticsAreValid
    && retrySemanticsAreValid
    && abandonSemanticsAreValid;
}

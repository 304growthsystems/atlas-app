import "server-only";
import { z } from "zod";
import { notFound, redirect } from "next/navigation";
import { buildArtworkWorkspace, type ArtworkWorkspaceRawAdvertiser, type ArtworkWorkspaceRawAsset, type ArtworkWorkspaceRawCampaign, type ArtworkWorkspaceRawData, type ArtworkWorkspaceRawMembership, type ArtworkWorkspaceRawOpportunity, type ArtworkWorkspaceRawPackage, type ArtworkWorkspaceRawPlacement, type ArtworkWorkspaceRawSlot, type ArtworkWorkspaceRawVersion } from "@/lib/view-models/artwork";
import {
  ARTWORK_INTAKE_RECOVERY_STATUSES,
  buildArtworkAssetIntakeRecoveryViewModel,
  type ArtworkAssetIntakeRecoveryRawRow,
  type ArtworkAssetIntakeRecoveryViewModel,
} from "@/lib/view-models/artwork-intake-recovery";
import {
  CAMPAIGN_PRODUCTION_BLOCKER_CODES,
  CAMPAIGN_PRODUCTION_STATUSES,
  buildCampaignProductionReadinessViewModel,
  type CampaignProductionReadinessBlockerCode,
  type CampaignProductionReadinessRawRow,
  type CampaignProductionReadinessViewModel,
  type CampaignProductionStatus,
} from "@/lib/view-models/campaign-production-readiness";
import {
  CampaignProductionPackageValidationError,
  buildCampaignProductionPackageViewModel,
  validateCampaignProductionPackageResult,
  type CampaignProductionPackageViewModel,
} from "@/lib/view-models/campaign-production-package";
import {
  CampaignProductionCloseoutValidationError,
  buildCampaignProductionCloseoutViewModel,
  validateCampaignProductionCloseoutResult,
  type CampaignProductionCloseoutViewModel,
} from "@/lib/view-models/campaign-production-closeout";
import { hasExactOwnDataKeys } from "@/lib/validation";

export class ApplicationQueryError extends Error {
  constructor(public readonly operation: string) { super("APPLICATION_QUERY_FAILED"); this.name = "ApplicationQueryError"; }
}

export type CampaignProductionPackageQueryFailure =
  | "AUTH_REQUIRED"
  | "CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID"
  | "CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED"
  | "CAMPAIGN_NOT_FOUND"
  | "CAMPAIGN_PRODUCTION_PACKAGE_REQUIRED"
  | "CAMPAIGN_PRODUCTION_PACKAGE_UNAVAILABLE"
  | "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE";

export class CampaignProductionPackageQueryError extends ApplicationQueryError {
  constructor(public readonly code: CampaignProductionPackageQueryFailure) {
    super("campaign production package");
    this.name = "CampaignProductionPackageQueryError";
  }
}

export class CampaignProductionCloseoutQueryError extends ApplicationQueryError {
  constructor() {
    super("campaign production closeout");
    this.name = "CampaignProductionCloseoutQueryError";
  }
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

function artworkAdvertisingContext(value: unknown): {
  placements: ArtworkWorkspaceRawPlacement[];
  advertisers: ArtworkWorkspaceRawAdvertiser[];
  opportunities: ArtworkWorkspaceRawOpportunity[];
} {
  const plain = (candidate: unknown): candidate is Record<string, unknown> => {
    if (!candidate || typeof candidate !== "object" || Array.isArray(candidate)) return false;
    const prototype = Object.getPrototypeOf(candidate);
    return prototype === Object.prototype || prototype === null;
  };
  if (!plain(value)
    || Object.keys(value).length !== 3
    || !Array.isArray(value.placements)
    || !Array.isArray(value.advertisers)
    || !Array.isArray(value.opportunities)
    || value.placements.length > 2000
    || value.advertisers.length > 2000
    || value.opportunities.length > 2000) {
    throw new ApplicationQueryError("artwork workspace advertising context");
  }
  const placementKeys = ["id", "status", "canceled_at", "artwork_status", "campaign_id", "campaign_slot_id", "advertiser_id", "opportunity_id", "assigned_membership_id"];
  const advertiserKeys = ["id", "name", "category"];
  const opportunityKeys = ["id", "assigned_membership_id"];
  const identifier = (candidate: unknown) => typeof candidate === "string"
    && candidate.length > 0 && candidate.length <= 100;
  const exactKeys = (row: unknown, keys: string[]) => plain(row)
    && Object.keys(row).length === keys.length
    && keys.every((key) => Object.hasOwn(row, key));
  if (!value.placements.every((row) => exactKeys(row, placementKeys)
      && identifier((row as Record<string, unknown>).id)
      && identifier((row as Record<string, unknown>).campaign_id)
      && identifier((row as Record<string, unknown>).campaign_slot_id)
      && identifier((row as Record<string, unknown>).advertiser_id)
      && identifier((row as Record<string, unknown>).opportunity_id))
    || !value.advertisers.every((row) => exactKeys(row, advertiserKeys)
      && identifier((row as Record<string, unknown>).id))
    || !value.opportunities.every((row) => exactKeys(row, opportunityKeys)
      && identifier((row as Record<string, unknown>).id))) {
    throw new ApplicationQueryError("artwork workspace advertising context");
  }
  return value as {
    placements: ArtworkWorkspaceRawPlacement[];
    advertisers: ArtworkWorkspaceRawAdvertiser[];
    opportunities: ArtworkWorkspaceRawOpportunity[];
  };
}

export async function getArtworkWorkspace({ supabase, organizationId, membership }: { supabase: QueryClient; organizationId: string; membership: { id: string; role: string; status?: string } }) {
  const advertising = artworkAdvertisingContext(requireQueryData<unknown>(
    "artwork workspace advertising context",
    await queryRpc<unknown>(supabase, "get_artwork_workspace_advertising_context", {
      p_org_id: organizationId,
    }),
  ));
  const { placements, advertisers, opportunities } = advertising;
  const campaignIds = unique(placements.map((placement) => placement.campaign_id));
  const slotIds = unique(placements.map((placement) => placement.campaign_slot_id));
  const placementIds = unique(placements.map((placement) => placement.id));

  const [campaigns, slots, packages] = await Promise.all([
    fetchByIds<ArtworkWorkspaceRawCampaign>(supabase, "campaigns", "id,name,territory,publication_date", organizationId, campaignIds, "name"),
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
  const displayRows = membershipIds.length
    ? requireQueryArrayData(
      "artwork workspace member display names",
      await queryRpc<unknown>(supabase, "get_organization_member_display_names", {
        p_org_id: organizationId,
        p_membership_ids: membershipIds,
      }),
      membershipIds.length,
    )
    : [];
  const memberships = memberAttributions(displayRows, membershipIds);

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

const MEMBER_DISPLAY_KEYS = [
  "membership_id", "display_name", "membership_status",
] as const;
const UNSAFE_MEMBER_NAME = /[<>\u0000-\u001f\u007f-\u009f]/u;
const UUID_IN_MEMBER_NAME = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/iu;
const INTERNAL_MEMBER_TOKEN = /(?:org1_[0-9a-f]{64}|[0-9a-f]{64}|organization_id|membership_id|profile_id|user_id|operation_id|storage\/|artwork-assets\/|artwork-intakes\/)/iu;

function safeMemberName(value: unknown): string | null {
  if (value === null) return null;
  if (typeof value !== "string") {
    throw new ApplicationQueryError("artwork workspace member display names");
  }
  const normalized = value.normalize("NFKC").trim();
  if ([...normalized].length < 1
    || [...normalized].length > 160
    || UNSAFE_MEMBER_NAME.test(normalized)
    || UUID_IN_MEMBER_NAME.test(normalized)
    || INTERNAL_MEMBER_TOKEN.test(normalized)
    || normalized.includes("@")) {
    return null;
  }
  return normalized;
}

function memberAttributions(
  displayRows: unknown[],
  requestedMembershipIds: string[],
): ArtworkWorkspaceRawMembership[] {
  const requested = new Set(requestedMembershipIds);
  const seen = new Set<string>();
  return displayRows.map((value) => {
    if (!hasExactOwnDataKeys(value, MEMBER_DISPLAY_KEYS)
      || typeof value.membership_id !== "string"
      || !requested.has(value.membership_id)
      || seen.has(value.membership_id)
      || (value.membership_status !== "active"
        && value.membership_status !== "archived")) {
      throw new ApplicationQueryError("artwork workspace member display names");
    }
    seen.add(value.membership_id);
    return {
      id: value.membership_id,
      role: "",
      status: value.membership_status,
      display_name: safeMemberName(value.display_name),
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

const CANONICAL_UUID_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
const CAMPAIGN_PRODUCTION_COUNT_CEILING = 500;
const CAMPAIGN_PRODUCTION_READINESS_OPERATION =
  "campaign production readiness";
const CAMPAIGN_PRODUCTION_READINESS_RPC =
  "get_campaign_production_readiness";
const CAMPAIGN_PRODUCTION_READINESS_ROLES = new Set([
  "owner",
  "administrator",
  "finance",
  "sales_manager",
  "designer",
]);
const PRECISE_FINANCIAL_READINESS_ROLES = new Set([
  "owner",
  "administrator",
  "finance",
]);
const CAMPAIGN_PRODUCTION_READINESS_KEYS = [
  "campaign_id",
  "campaign_status",
  "configured_slot_count",
  "actual_slot_count",
  "eligible_placement_count",
  "artwork_ready_placement_count",
  "financially_satisfied_placement_count",
  "composition_ready",
  "artwork_ready",
  "financial_ready",
  "overall_ready",
  "evidence_conflict_detected",
  "blocker_code",
  "released",
  "released_at",
] as const;

type CampaignProductionReadinessResultRow = CampaignProductionReadinessRawRow | {
  campaign_id: string;
  campaign_status: null;
  configured_slot_count: null;
  actual_slot_count: null;
  eligible_placement_count: null;
  artwork_ready_placement_count: null;
  financially_satisfied_placement_count: null;
  composition_ready: false;
  artwork_ready: false;
  financial_ready: false;
  overall_ready: false;
  evidence_conflict_detected: false;
  blocker_code: "campaign_not_available";
  released: false;
  released_at: null;
};

function isCanonicalUuid(value: unknown): value is string {
  return typeof value === "string" && CANONICAL_UUID_PATTERN.test(value);
}

function isCampaignProductionCount(value: unknown): value is number {
  return typeof value === "number"
    && Number.isSafeInteger(value)
    && value >= 0
    && value <= CAMPAIGN_PRODUCTION_COUNT_CEILING;
}

function isExactPlainDataObject(value: unknown): value is Record<string, unknown> {
  if (!value || typeof value !== "object" || Array.isArray(value)) return false;
  const prototype = Object.getPrototypeOf(value);
  if (prototype !== Object.prototype && prototype !== null) return false;

  const ownKeys = Reflect.ownKeys(value);
  if (
    ownKeys.length !== CAMPAIGN_PRODUCTION_READINESS_KEYS.length
    || ownKeys.some((key) => typeof key !== "string")
    || !CAMPAIGN_PRODUCTION_READINESS_KEYS.every((key) => ownKeys.includes(key))
  ) {
    return false;
  }

  return CAMPAIGN_PRODUCTION_READINESS_KEYS.every((key) => {
    const descriptor = Object.getOwnPropertyDescriptor(value, key);
    return descriptor !== undefined
      && Object.hasOwn(descriptor, "value")
      && descriptor.get === undefined
      && descriptor.set === undefined;
  });
}

function isCampaignProductionStatus(
  value: unknown,
): value is CampaignProductionStatus {
  return typeof value === "string"
    && (CAMPAIGN_PRODUCTION_STATUSES as readonly string[]).includes(value);
}

function isCampaignProductionBlocker(
  value: unknown,
): value is CampaignProductionReadinessBlockerCode {
  return typeof value === "string"
    && (CAMPAIGN_PRODUCTION_BLOCKER_CODES as readonly string[]).includes(value);
}

function isValidReleasedAt(value: unknown): value is string {
  return typeof value === "string"
    && POSTGREST_TIMESTAMP_SCHEMA.safeParse(value).success
    && Number.isFinite(Date.parse(value));
}

function isCampaignNotAvailableRow(
  row: Record<string, unknown>,
  campaignId: string,
): row is CampaignProductionReadinessResultRow & {
  blocker_code: "campaign_not_available";
} {
  return row.campaign_id === campaignId
    && row.campaign_status === null
    && row.configured_slot_count === null
    && row.actual_slot_count === null
    && row.eligible_placement_count === null
    && row.artwork_ready_placement_count === null
    && row.financially_satisfied_placement_count === null
    && row.composition_ready === false
    && row.artwork_ready === false
    && row.financial_ready === false
    && row.overall_ready === false
    && row.evidence_conflict_detected === false
    && row.blocker_code === "campaign_not_available"
    && row.released === false
    && row.released_at === null;
}

function hasValidCampaignReadinessSemantics(
  row: CampaignProductionReadinessRawRow,
  role: string,
): boolean {
  const countValues = [
    row.configured_slot_count,
    row.actual_slot_count,
    row.eligible_placement_count,
    row.artwork_ready_placement_count,
    row.financially_satisfied_placement_count,
  ];
  const isPreciseFinancialRole = PRECISE_FINANCIAL_READINESS_ROLES.has(role);

  if (row.blocker_code === "wrong_campaign_status") {
    return row.campaign_status !== "proofing"
      && isCampaignProductionCount(row.configured_slot_count)
      && countValues.slice(1).every((count) => count === null)
      && !row.composition_ready
      && !row.artwork_ready
      && !row.financial_ready
      && !row.overall_ready
      && !row.evidence_conflict_detected;
  }

  if (row.blocker_code === "resource_limit") {
    return row.campaign_status === "proofing"
      && countValues.every((count) => count === null)
      && !row.composition_ready
      && !row.artwork_ready
      && !row.financial_ready
      && !row.overall_ready
      && !row.evidence_conflict_detected;
  }

  if (
    row.campaign_status !== "proofing"
    || !countValues.slice(0, 4).every(isCampaignProductionCount)
    || (isPreciseFinancialRole
      ? !isCampaignProductionCount(row.financially_satisfied_placement_count)
      : row.financially_satisfied_placement_count !== null)
  ) {
    return false;
  }

  const actual = row.actual_slot_count as number;
  const eligible = row.eligible_placement_count as number;
  const artworkReady = row.artwork_ready_placement_count as number;
  const financiallyReady = row.financially_satisfied_placement_count;
  if (
    eligible > actual
    || artworkReady > eligible
    || (financiallyReady !== null && financiallyReady > eligible)
    || (!row.composition_ready
      && (row.artwork_ready || row.financial_ready || row.overall_ready))
    || (row.artwork_ready && (eligible === 0 || artworkReady !== eligible))
    || (row.financial_ready && (
      eligible === 0
      || (financiallyReady !== null && financiallyReady !== eligible)
    ))
    || (row.overall_ready !== (
      row.composition_ready && row.artwork_ready && row.financial_ready
    ))
    || ((row.blocker_code === null) !== row.overall_ready)
    || (row.overall_ready && row.evidence_conflict_detected)
  ) {
    return false;
  }

  const compositionBlockers = new Set<CampaignProductionReadinessBlockerCode>([
    "campaign_data_invalid", "no_slots", "slot_count_mismatch",
    "house_ad_unsupported", "slot_not_ready", "placement_conflict",
    "relationship_conflict", "category_conflict",
  ]);
  const artworkBlockers = new Set<CampaignProductionReadinessBlockerCode>([
    "artwork_not_ready", "artwork_conflict",
  ]);
  const financialBlockers = new Set<CampaignProductionReadinessBlockerCode>([
    "financial_not_ready", "financial_requirement_missing",
    "financial_unsatisfied", "financial_conflict",
  ]);

  if (row.blocker_code !== null) {
    if (compositionBlockers.has(row.blocker_code) && row.composition_ready) {
      return false;
    }
    if (
      artworkBlockers.has(row.blocker_code)
      && (!row.composition_ready || row.artwork_ready)
    ) {
      return false;
    }
    if (
      financialBlockers.has(row.blocker_code)
      && (!row.composition_ready || !row.artwork_ready || row.financial_ready)
    ) {
      return false;
    }
  }

  if (isPreciseFinancialRole) {
    if (row.blocker_code === "financial_not_ready") return false;
  } else {
    if ([
      "financial_requirement_missing",
      "financial_unsatisfied",
      "financial_conflict",
    ].includes(row.blocker_code ?? "")) {
      return false;
    }
    const visibleConflict = [
      "placement_conflict",
      "relationship_conflict",
      "category_conflict",
      "artwork_conflict",
    ].includes(row.blocker_code ?? "");
    if (row.evidence_conflict_detected !== visibleConflict) return false;
  }

  return true;
}

function validateCampaignProductionReadinessRow(
  value: unknown,
  campaignId: string,
  role: string,
): CampaignProductionReadinessResultRow {
  if (!isExactPlainDataObject(value)) {
    throw new ApplicationQueryError(CAMPAIGN_PRODUCTION_READINESS_OPERATION);
  }

  if (isCampaignNotAvailableRow(value, campaignId)) return value;

  const row = value as Record<string, unknown>;
  if (
    row.campaign_id !== campaignId
    || !isCampaignProductionStatus(row.campaign_status)
    || !(row.configured_slot_count === null
      || isCampaignProductionCount(row.configured_slot_count))
    || !(row.actual_slot_count === null
      || isCampaignProductionCount(row.actual_slot_count))
    || !(row.eligible_placement_count === null
      || isCampaignProductionCount(row.eligible_placement_count))
    || !(row.artwork_ready_placement_count === null
      || isCampaignProductionCount(row.artwork_ready_placement_count))
    || !(row.financially_satisfied_placement_count === null
      || isCampaignProductionCount(row.financially_satisfied_placement_count))
    || typeof row.composition_ready !== "boolean"
    || typeof row.artwork_ready !== "boolean"
    || typeof row.financial_ready !== "boolean"
    || typeof row.overall_ready !== "boolean"
    || typeof row.evidence_conflict_detected !== "boolean"
    || !(row.blocker_code === null
      || isCampaignProductionBlocker(row.blocker_code))
    || row.blocker_code === "campaign_not_available"
    || typeof row.released !== "boolean"
    || !(row.released_at === null || isValidReleasedAt(row.released_at))
    || (row.released
      ? row.released_at === null
      : row.released_at !== null)
  ) {
    throw new ApplicationQueryError(CAMPAIGN_PRODUCTION_READINESS_OPERATION);
  }

  const typedRow = row as CampaignProductionReadinessRawRow;
  if (!hasValidCampaignReadinessSemantics(typedRow, role)) {
    throw new ApplicationQueryError(CAMPAIGN_PRODUCTION_READINESS_OPERATION);
  }
  return typedRow;
}

export async function loadCampaignProductionReadiness(
  campaignId: string,
): Promise<CampaignProductionReadinessViewModel> {
  if (!isCanonicalUuid(campaignId)) {
    throw new ApplicationQueryError(CAMPAIGN_PRODUCTION_READINESS_OPERATION);
  }

  // Load the context boundary lazily because auth.ts reuses the generic query
  // error helper from this module.
  const { getCurrentContext } = await import("@/lib/auth");
  const { supabase, organizationId, membership } = await getCurrentContext();
  if (!CAMPAIGN_PRODUCTION_READINESS_ROLES.has(membership.role)) {
    redirect("/campaigns?error=unauthorized");
  }

  const result = await queryRpc<unknown>(
    supabase as unknown as QueryClient,
    CAMPAIGN_PRODUCTION_READINESS_RPC,
    {
      p_org_id: organizationId,
      p_campaign_id: campaignId,
    },
  );
  const rows = requireQueryArrayData(
    CAMPAIGN_PRODUCTION_READINESS_OPERATION,
    result,
    1,
  );
  if (rows.length !== 1) {
    throw new ApplicationQueryError(CAMPAIGN_PRODUCTION_READINESS_OPERATION);
  }

  const row = validateCampaignProductionReadinessRow(
    rows[0],
    campaignId,
    membership.role,
  );
  if (row.blocker_code === "campaign_not_available") notFound();

  return buildCampaignProductionReadinessViewModel(row);
}

const CAMPAIGN_PRODUCTION_PACKAGE_RPC = "get_campaign_production_package";
const CAMPAIGN_PRODUCTION_PACKAGE_ROLES = new Set([
  "owner", "administrator", "designer",
]);
const CAMPAIGN_PRODUCTION_PACKAGE_FAILURES = new Set<CampaignProductionPackageQueryFailure>([
  "AUTH_REQUIRED",
  "CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID",
  "CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED",
  "CAMPAIGN_NOT_FOUND",
  "CAMPAIGN_PRODUCTION_PACKAGE_REQUIRED",
  "CAMPAIGN_PRODUCTION_PACKAGE_UNAVAILABLE",
  "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
]);

function packageQueryFailure(error: unknown): CampaignProductionPackageQueryFailure {
  const message = typeof error === "object" && error !== null
    && "message" in error && typeof error.message === "string"
    ? error.message
    : "";
  for (const failure of CAMPAIGN_PRODUCTION_PACKAGE_FAILURES) {
    if (message.includes(failure)) return failure;
  }
  return "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE";
}

export async function loadCampaignProductionPackage(
  campaignId: string,
): Promise<CampaignProductionPackageViewModel> {
  if (!isCanonicalUuid(campaignId)) {
    throw new CampaignProductionPackageQueryError(
      "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
    );
  }

  const { getCurrentContext } = await import("@/lib/auth");
  const { supabase, organizationId, membership } = await getCurrentContext();
  if (!CAMPAIGN_PRODUCTION_PACKAGE_ROLES.has(membership.role)) {
    throw new CampaignProductionPackageQueryError(
      "CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED",
    );
  }

  const result = await queryRpc<unknown>(
    supabase as unknown as QueryClient,
    CAMPAIGN_PRODUCTION_PACKAGE_RPC,
    { p_org_id: organizationId, p_campaign_id: campaignId },
  );
  if (result.error) {
    throw new CampaignProductionPackageQueryError(
      packageQueryFailure(result.error),
    );
  }
  if (!Array.isArray(result.data) || result.data.length !== 1) {
    throw new CampaignProductionPackageQueryError(
      "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
    );
  }

  try {
    return buildCampaignProductionPackageViewModel(
      validateCampaignProductionPackageResult(result.data[0], campaignId),
    );
  } catch (error) {
    if (error instanceof CampaignProductionPackageValidationError) {
      throw new CampaignProductionPackageQueryError(
        "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
      );
    }
    throw error;
  }
}

export async function loadCampaignProductionCloseout(
  campaignId: string,
): Promise<CampaignProductionCloseoutViewModel> {
  if (!isCanonicalUuid(campaignId)) throw new CampaignProductionCloseoutQueryError();
  const { getCurrentContext } = await import("@/lib/auth");
  const { supabase, organizationId, membership } = await getCurrentContext();
  if (!["owner", "administrator", "designer", "finance"].includes(membership.role)) {
    throw new CampaignProductionCloseoutQueryError();
  }
  const result = await queryRpc<unknown>(
    supabase as unknown as QueryClient,
    "get_campaign_production_closeout",
    { p_org_id: organizationId, p_campaign_id: campaignId },
  );
  if (result.error || !Array.isArray(result.data) || result.data.length !== 1) {
    throw new CampaignProductionCloseoutQueryError();
  }
  try {
    return buildCampaignProductionCloseoutViewModel(
      validateCampaignProductionCloseoutResult(result.data[0], campaignId),
    );
  } catch (error) {
    if (error instanceof CampaignProductionCloseoutValidationError) {
      throw new CampaignProductionCloseoutQueryError();
    }
    throw error;
  }
}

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

import { permittedArtworkTransitions, type InternalRole } from "@/lib/security";
import { acceptedArtworkAssetMimeTypes } from "@/lib/artwork-asset-access";

export const ARTWORK_STATUSES = ["not_requested", "requested", "received", "revision_required", "approved", "print_ready"] as const;
export type ArtworkStatus = (typeof ARTWORK_STATUSES)[number];
export const ARTWORK_NEEDS_ATTENTION_STATUS = "needs_attention" as const;
export type ArtworkGroupStatus = ArtworkStatus | typeof ARTWORK_NEEDS_ATTENTION_STATUS;

export type SubmissionSource = "staff_entered" | "advertiser_supplied" | "designer_created";

export interface ArtworkWorkspaceRawPlacement {
  id: string;
  status: string;
  canceled_at: string | null;
  artwork_status: string;
  campaign_id: string;
  campaign_slot_id: string | null;
  advertiser_id: string;
  opportunity_id: string | null;
  assigned_membership_id: string | null;
}

export interface ArtworkWorkspaceRawCampaign { id: string; name: string; territory: string | null; publication_date: string | null; }
export interface ArtworkWorkspaceRawAdvertiser { id: string; name: string; category: string | null; }
export interface ArtworkWorkspaceRawOpportunity { id: string; assigned_membership_id: string | null; }
export interface ArtworkWorkspaceRawSlot { id: string; identifier: string | null; side_or_section: string | null; }
export interface ArtworkWorkspaceRawMembership { id: string; role: string; status: string; display_name: string | null; }

export interface ArtworkWorkspaceRawPackage {
  id: string;
  placement_id: string;
  requirement_summary: string;
  required_asset_count: number;
  requested_at: string;
  due_at: string;
  requested_by_membership_id: string | null;
  current_version_id: string | null;
}

export interface ArtworkWorkspaceRawVersion {
  id: string;
  artwork_package_id: string;
  version_number: number;
  submission_source: SubmissionSource;
  submitted_at: string;
  submitted_by_membership_id: string | null;
  notes: string | null;
}

export interface ArtworkWorkspaceRawAsset {
  id: string;
  artwork_version_id: string;
  asset_role: string;
  original_filename: string;
  mime_type: string;
  byte_size: number;
  metadata: unknown;
}

export interface ArtworkWorkspaceRawData {
  placements: ArtworkWorkspaceRawPlacement[];
  campaigns: ArtworkWorkspaceRawCampaign[];
  advertisers: ArtworkWorkspaceRawAdvertiser[];
  opportunities: ArtworkWorkspaceRawOpportunity[];
  slots: ArtworkWorkspaceRawSlot[];
  memberships: ArtworkWorkspaceRawMembership[];
  packages: ArtworkWorkspaceRawPackage[];
  versions: ArtworkWorkspaceRawVersion[];
  assets: ArtworkWorkspaceRawAsset[];
}

export interface ArtworkAssetViewModel {
  id: string | null;
  assetRole: string;
  originalFilename: string;
  mimeType: string;
  byteSize: number;
  byteSizeLabel: string;
  metadata: Array<[string, string]>;
  accessEligible: boolean;
}

export interface ArtworkVersionViewModel {
  id: string;
  versionNumber: number;
  submissionSource: string;
  submittedAt: string;
  submittedAtLabel: string;
  submitter: string;
  notes: string | null;
  isCurrent: boolean;
  assets: ArtworkAssetViewModel[];
}

export interface ArtworkPackageViewModel {
  id: string;
  requirementSummary: string;
  requiredAssetCount: number;
  requestedAt: string;
  requestedAtLabel: string;
  dueAt: string;
  dueAtLabel: string;
  requestedBy: string;
  currentVersion: ArtworkVersionViewModel | null;
  versions: ArtworkVersionViewModel[];
}

export interface ArtworkActionViewModel { label: string; available: boolean; }

export interface ArtworkPlacementViewModel {
  id: string;
  campaignId: string;
  campaignName: string;
  campaignDetail: string;
  advertiserName: string;
  advertiserDetail: string;
  opportunityId: string | null;
  slotLabel: string;
  placementStatus: string;
  isCanceled: boolean;
  artworkStatus: ArtworkGroupStatus;
  artworkStatusLabel: string;
  dueAtLabel: string;
  isOverdue: boolean;
  requiredAssetCount: number | null;
  currentVersionNumber: number | null;
  mostRecentSubmissionLabel: string;
  assignee: string;
  package: ArtworkPackageViewModel | null;
  canAccessArtworkAssets: boolean;
  canRequestCurrentArtworkRevision: boolean;
  canApproveCurrentArtwork: boolean;
  canReleaseCurrentArtworkForPrint: boolean;
  actions: ArtworkActionViewModel[];
  warnings: string[];
}

export interface ArtworkStatusGroupViewModel { status: ArtworkGroupStatus; label: string; placements: ArtworkPlacementViewModel[]; }
export interface ArtworkWorkspaceViewModel { placements: ArtworkPlacementViewModel[]; groups: ArtworkStatusGroupViewModel[]; }

const STATUS_LABELS: Record<ArtworkStatus, string> = {
  not_requested: "Not requested",
  requested: "Requested",
  received: "Received",
  revision_required: "Revision required",
  approved: "Approved",
  print_ready: "Print ready",
};

const NEEDS_ATTENTION_LABEL = "Needs attention";

const SOURCE_LABELS: Record<SubmissionSource, string> = {
  staff_entered: "Staff entered",
  advertiser_supplied: "Advertiser supplied",
  designer_created: "Designer created",
};

const METADATA_LABELS: Record<string, string> = {
  width_px: "Width",
  height_px: "Height",
  page_count: "Pages",
  color_space: "Color space",
};

export function artworkStatusLabel(status: string): string {
  if (isArtworkStatus(status)) return STATUS_LABELS[status];
  if (status === ARTWORK_NEEDS_ATTENTION_STATUS) return NEEDS_ATTENTION_LABEL;
  return "Artwork status unavailable";
}

export function submissionSourceLabel(source: string): string {
  return source in SOURCE_LABELS ? SOURCE_LABELS[source as SubmissionSource] : "Unknown source";
}

export function formatBytes(value: unknown): string {
  const bytes = typeof value === "number" && Number.isFinite(value) ? value : 0;
  if (bytes <= 0) return "0 B";
  const units = ["B", "KiB", "MiB", "GiB"];
  let size = bytes;
  let unit = 0;
  while (size >= 1024 && unit < units.length - 1) { size /= 1024; unit += 1; }
  return `${Number.isInteger(size) ? size : size.toFixed(1)} ${units[unit]}`;
}

export function formatDateTime(value: string | null | undefined): string {
  if (!value) return "Not available";
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return "Not available";
  return new Intl.DateTimeFormat("en-US", { dateStyle: "medium", timeStyle: "short" }).format(date);
}

export function isArtworkOverdue(status: string, dueAt: string | null | undefined, now = new Date(), isCanceled = false): boolean {
  if (isCanceled || status !== "requested" || !dueAt) return false;
  const due = new Date(dueAt);
  return !Number.isNaN(due.getTime()) && due.getTime() < now.getTime();
}

export function buildArtworkWorkspace(raw: ArtworkWorkspaceRawData, membership: { id: string; role: string; status?: string }, now = new Date()): ArtworkWorkspaceViewModel {
  const campaigns = new Map(raw.campaigns.map((campaign) => [campaign.id, campaign]));
  const advertisers = new Map(raw.advertisers.map((advertiser) => [advertiser.id, advertiser]));
  const opportunities = new Map(raw.opportunities.map((opportunity) => [opportunity.id, opportunity]));
  const slots = new Map(raw.slots.map((slot) => [slot.id, slot]));
  const memberships = new Map(raw.memberships.map((item) => [item.id, item]));
  const packagesByPlacement = groupBy(raw.packages, (item) => item.placement_id);
  const assetsByVersion = groupBy(raw.assets, (asset) => asset.artwork_version_id);
  const versionsByPackage = groupBy(raw.versions, (version) => version.artwork_package_id);
  const versionsById = new Map(raw.versions.map((version) => [version.id, version]));
  const assetIdCounts = raw.assets.reduce((counts, asset) => {
    if (isUuid(asset.id)) counts.set(asset.id, (counts.get(asset.id) ?? 0) + 1);
    return counts;
  }, new Map<string, number>());
  const actorIsActive = membership.status === undefined || membership.status === "active";

  const placements = raw.placements.map((placement) => {
    const campaign = campaigns.get(placement.campaign_id);
    const advertiser = advertisers.get(placement.advertiser_id);
    const opportunity = placement.opportunity_id ? opportunities.get(placement.opportunity_id) : undefined;
    const slot = placement.campaign_slot_id ? slots.get(placement.campaign_slot_id) : undefined;
    const packages = packagesByPlacement.get(placement.id) ?? [];
    const artworkPackage = packages.length === 1 ? packages[0] : null;
    const versions = artworkPackage ? (versionsByPackage.get(artworkPackage.id) ?? []).slice().sort(compareVersions) : [];
    const currentVersionId = artworkPackage?.current_version_id ?? null;
    const duplicateVersionNumbers = hasDuplicateVersionNumbers(versions);
    const mappedVersions = versions.map((version) => ({
      id: version.id,
      versionNumber: version.version_number,
      submissionSource: submissionSourceLabel(version.submission_source),
      submittedAt: version.submitted_at,
      submittedAtLabel: formatDateTime(version.submitted_at),
      submitter: membershipLabel(memberships.get(version.submitted_by_membership_id ?? "")),
      notes: cleanText(version.notes),
      isCurrent: version.id === currentVersionId,
      assets: (assetsByVersion.get(version.id) ?? []).map((asset) =>
        toAssetViewModel(asset, assetIdCounts.get(asset.id) === 1)),
    }));
    const currentVersion = mappedVersions.find((version) => version.isCurrent) ?? null;
    const mostRecentSubmission = mappedVersions[0] ?? null;
    const isCanceled = placement.status === "canceled" || Boolean(placement.canceled_at);
    const recognizedArtworkStatus = isArtworkStatus(placement.artwork_status) ? placement.artwork_status : null;
    const artworkStatus = recognizedArtworkStatus ?? ARTWORK_NEEDS_ATTENTION_STATUS;
    const packageConsistency = evaluatePackageConsistency(recognizedArtworkStatus, packages, artworkPackage, versions, currentVersion, versionsById);
    const isAssigned = actorIsActive && (membership.id === placement.assigned_membership_id || membership.id === opportunity?.assigned_membership_id);
    const hasMalformedVersions = versions.some(
      (version) => !isValidArtworkVersionPresentation(version),
    );
    const hasInvalidAssets = mappedVersions.some((version) =>
      version.assets.some((asset) => !asset.accessEligible));
    const warnings = buildWarnings({ isCanceled, recognizedArtworkStatus, packages, packageConsistency, duplicateVersionNumbers, hasInvalidAssets });
    const canDisplayWorkflowActions = actorIsActive && !isCanceled && Boolean(recognizedArtworkStatus) && packageConsistency.isConsistent && !duplicateVersionNumbers;
    const canAccessArtworkAssets =
      actorIsActive
      && canViewArtworkHistory(membership.role, isAssigned)
      && Boolean(recognizedArtworkStatus)
      && artworkPackage !== null
      && packageConsistency.isConsistent
      && !duplicateVersionNumbers
      && !hasInvalidAssets;
    const permittedReviewTransitions = recognizedArtworkStatus
      ? permittedArtworkTransitions(membership.role, recognizedArtworkStatus, isAssigned)
      : [];
    const canReviewCurrentArtwork =
      actorIsActive
      && !isCanceled
      && recognizedArtworkStatus === "received"
      && artworkPackage !== null
      && currentVersion !== null
      && currentVersion.id === currentVersionId
      && packageConsistency.isConsistent
      && !duplicateVersionNumbers
      && !hasInvalidAssets
      && canViewArtworkHistory(membership.role, isAssigned);
    const canReleaseCurrentArtworkForPrint =
      actorIsActive
      && !isCanceled
      && recognizedArtworkStatus === "approved"
      && artworkPackage !== null
      && currentVersion !== null
      && currentVersion.id === currentVersionId
      && packageConsistency.isConsistent
      && !duplicateVersionNumbers
      && !hasMalformedVersions
      && !hasInvalidAssets
      && canViewArtworkHistory(membership.role, false)
      && canReleaseArtworkForPrint(membership.role);

    return {
      id: placement.id,
      campaignId: placement.campaign_id,
      campaignName: campaign?.name ?? "Campaign unavailable",
      campaignDetail: [campaign?.territory, campaign?.publication_date].filter(Boolean).join(" · ") || "Campaign details unavailable",
      advertiserName: advertiser?.name ?? "Advertiser unavailable",
      advertiserDetail: advertiser?.category ?? "Category unavailable",
      opportunityId: placement.opportunity_id,
      slotLabel: [slot?.identifier, slot?.side_or_section].filter(Boolean).join(" · ") || "Slot unavailable",
      placementStatus: placement.status,
      isCanceled,
      artworkStatus,
      artworkStatusLabel: artworkStatusLabel(artworkStatus),
      dueAtLabel: artworkPackage ? formatDateTime(artworkPackage.due_at) : "No request due date",
      isOverdue: artworkPackage ? isArtworkOverdue(artworkStatus, artworkPackage.due_at, now, isCanceled) : false,
      requiredAssetCount: artworkPackage?.required_asset_count ?? null,
      currentVersionNumber: currentVersion?.versionNumber ?? null,
      mostRecentSubmissionLabel: mostRecentSubmission?.submittedAtLabel ?? "No submissions",
      assignee: membershipLabel(memberships.get(placement.assigned_membership_id ?? "")),
      package: artworkPackage ? {
        id: artworkPackage.id,
        requirementSummary: artworkPackage.requirement_summary,
        requiredAssetCount: artworkPackage.required_asset_count,
        requestedAt: artworkPackage.requested_at,
        requestedAtLabel: formatDateTime(artworkPackage.requested_at),
        dueAt: artworkPackage.due_at,
        dueAtLabel: formatDateTime(artworkPackage.due_at),
        requestedBy: membershipLabel(memberships.get(artworkPackage.requested_by_membership_id ?? "")),
        currentVersion,
        versions: mappedVersions,
      } : null,
      canAccessArtworkAssets,
      canRequestCurrentArtworkRevision: canReviewCurrentArtwork
        && permittedReviewTransitions.includes("revision_required"),
      canApproveCurrentArtwork: canReviewCurrentArtwork
        && permittedReviewTransitions.includes("approved"),
      canReleaseCurrentArtworkForPrint,
      actions: canDisplayWorkflowActions && recognizedArtworkStatus ? nextArtworkActions(recognizedArtworkStatus, membership.role, isAssigned) : [],
      warnings,
    } satisfies ArtworkPlacementViewModel;
  });

  const groups: ArtworkStatusGroupViewModel[] = ARTWORK_STATUSES.map((status) => ({ status, label: STATUS_LABELS[status], placements: placements.filter((placement) => placement.artworkStatus === status) }));
  const needsAttention = placements.filter((placement) => placement.artworkStatus === ARTWORK_NEEDS_ATTENTION_STATUS);
  if (needsAttention.length > 0) groups.push({ status: ARTWORK_NEEDS_ATTENTION_STATUS, label: NEEDS_ATTENTION_LABEL, placements: needsAttention });

  return {
    placements,
    groups,
  };
}

function toAssetViewModel(
  asset: ArtworkWorkspaceRawAsset,
  hasUniqueValidId: boolean,
): ArtworkAssetViewModel {
  const accessEligible =
    hasUniqueValidId
    && isValidArtworkAssetPresentation(asset);

  return {
    id: accessEligible ? asset.id : null,
    assetRole: asset.asset_role,
    originalFilename: asset.original_filename,
    mimeType: asset.mime_type,
    byteSize: asset.byte_size,
    byteSizeLabel: formatBytes(asset.byte_size),
    metadata: safeMetadata(asset.metadata),
    accessEligible,
  };
}

function nextArtworkActions(status: ArtworkStatus, role: string, isAssigned: boolean): ArtworkActionViewModel[] {
  if (["owner", "administrator", "sales_manager", "designer"].includes(role) || (role === "salesperson" && isAssigned)) {
    if (status === "not_requested") return [{ label: "Request artwork", available: true }];
    if (status === "requested") return [{ label: "Record received version", available: true }];
    if (status === "revision_required") return [{ label: "Submit revised version", available: true }];
  }

  const transitions = permittedArtworkTransitions(role, status, isAssigned);
  return transitions.flatMap((transition) => {
    if (transition === "revision_required") return [{ label: "Request revision", available: true }];
    if (transition === "approved") return [{ label: "Approve artwork", available: true }];
    if (transition === "print_ready") return [{ label: "Mark print ready", available: true }];
    return [];
  });
}

interface PackageConsistencyResult { isConsistent: boolean; warnings: string[]; }

function evaluatePackageConsistency(status: ArtworkStatus | null, packages: ArtworkWorkspaceRawPackage[], artworkPackage: ArtworkWorkspaceRawPackage | null, versions: ArtworkWorkspaceRawVersion[], currentVersion: ArtworkVersionViewModel | null, versionsById: Map<string, ArtworkWorkspaceRawVersion>): PackageConsistencyResult {
  if (!status) return { isConsistent: false, warnings: [] };
  if (packages.length > 1) return { isConsistent: false, warnings: ["Multiple artwork packages exist for this placement. Workflow actions are unavailable until the data is corrected."] };

  const warnings: string[] = [];
  if (status === "not_requested") {
    if (artworkPackage) warnings.push("Artwork is marked not requested, but package details exist.");
    return { isConsistent: warnings.length === 0, warnings };
  }

  if (!artworkPackage) return { isConsistent: false, warnings: ["Artwork package details are unavailable for this status."] };

  if (status === "requested") {
    if (artworkPackage.current_version_id || versions.length > 0) warnings.push("Artwork is still requested, but version history or a current version pointer exists.");
    return { isConsistent: warnings.length === 0, warnings };
  }

  if (["revision_required", "received", "approved", "print_ready"].includes(status)) {
    if (!artworkPackage.current_version_id) warnings.push("Current artwork version is unavailable.");
    else if (!versionsById.has(artworkPackage.current_version_id)) warnings.push("Current artwork version pointer does not reference an available version.");
    else if (versionsById.get(artworkPackage.current_version_id)?.artwork_package_id !== artworkPackage.id) warnings.push("Current artwork version pointer references another package.");
    else if (!currentVersion) warnings.push("Current artwork version is unavailable for this package.");
  }

  return { isConsistent: warnings.length === 0, warnings };
}

function buildWarnings({ isCanceled, recognizedArtworkStatus, packages, packageConsistency, duplicateVersionNumbers, hasInvalidAssets }: { isCanceled: boolean; recognizedArtworkStatus: ArtworkStatus | null; packages: ArtworkWorkspaceRawPackage[]; packageConsistency: PackageConsistencyResult; duplicateVersionNumbers: boolean; hasInvalidAssets: boolean }): string[] {
  const warnings: string[] = [];
  if (isCanceled) warnings.push("This placement is canceled and shown for historical context.");
  if (!recognizedArtworkStatus) warnings.push("Artwork status unavailable.");
  warnings.push(...packageConsistency.warnings);
  if (packages.length === 1 && duplicateVersionNumbers) warnings.push("Duplicate artwork version numbers exist for this package. Workflow actions are unavailable until the data is corrected.");
  if (hasInvalidAssets) warnings.push("One or more artwork asset records could not be verified. Secure asset access is unavailable until the data is corrected.");
  return warnings;
}

function canViewArtworkHistory(role: string, isAssigned: boolean): boolean {
  return ["owner", "administrator", "sales_manager", "designer"].includes(role)
    || (role === "salesperson" && isAssigned);
}

function canReleaseArtworkForPrint(role: string): boolean {
  return ["owner", "administrator", "designer"].includes(role);
}

const UUID_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function isUuid(value: unknown): value is string {
  return typeof value === "string" && UUID_PATTERN.test(value);
}

function isValidArtworkVersionPresentation(
  version: ArtworkWorkspaceRawVersion,
): boolean {
  return typeof version.id === "string"
    && version.id.trim().length > 0
    && typeof version.artwork_package_id === "string"
    && version.artwork_package_id.trim().length > 0
    && Number.isSafeInteger(version.version_number)
    && version.version_number >= 1
    && Object.hasOwn(SOURCE_LABELS, version.submission_source)
    && typeof version.submitted_at === "string"
    && !Number.isNaN(new Date(version.submitted_at).getTime())
    && (
      version.submitted_by_membership_id === null
      || (
        typeof version.submitted_by_membership_id === "string"
        && version.submitted_by_membership_id.trim().length > 0
      )
    )
    && (version.notes === null || typeof version.notes === "string");
}

function isValidArtworkAssetPresentation(
  asset: ArtworkWorkspaceRawAsset,
): boolean {
  return isUuid(asset.id)
    && typeof asset.artwork_version_id === "string"
    && asset.artwork_version_id.length > 0
    && /^[a-z][a-z0-9_]{0,79}$/.test(asset.asset_role)
    && typeof asset.original_filename === "string"
    && asset.original_filename.trim().length > 0
    && asset.original_filename.length <= 255
    && !asset.original_filename.includes("/")
    && !asset.original_filename.includes("\\")
    && typeof asset.mime_type === "string"
    && (acceptedArtworkAssetMimeTypes as readonly string[]).includes(
      asset.mime_type,
    )
    && Number.isSafeInteger(asset.byte_size)
    && asset.byte_size >= 1
    && asset.byte_size <= 104857600;
}

function safeMetadata(metadata: unknown): Array<[string, string]> {
  if (!metadata || typeof metadata !== "object" || Array.isArray(metadata)) return [];
  return Object.entries(metadata as Record<string, unknown>).flatMap(([key, value]) => {
    if (!(key in METADATA_LABELS)) return [];
    if (!["string", "number", "boolean"].includes(typeof value)) return [];
    return [[METADATA_LABELS[key], String(value)]];
  });
}

function membershipLabel(membership: ArtworkWorkspaceRawMembership | undefined): string {
  if (!membership) return "Unavailable member";
  if (membership.status !== "active") return "Former member";
  const displayName = membership.display_name?.trim();
  return displayName ? displayName : "Unavailable member";
}

function cleanText(value: string | null): string | null {
  const clean = value?.trim();
  return clean ? clean : null;
}

function isArtworkStatus(value: string): value is ArtworkStatus {
  return (ARTWORK_STATUSES as readonly string[]).includes(value);
}

function groupBy<T>(items: T[], keyFor: (item: T) => string): Map<string, T[]> {
  return items.reduce((groups, item) => {
    const key = keyFor(item);
    groups.set(key, [...(groups.get(key) ?? []), item]);
    return groups;
  }, new Map<string, T[]>());
}

function compareVersions(left: ArtworkWorkspaceRawVersion, right: ArtworkWorkspaceRawVersion): number {
  return right.version_number - left.version_number || left.id.localeCompare(right.id);
}

function hasDuplicateVersionNumbers(versions: ArtworkWorkspaceRawVersion[]): boolean {
  const seen = new Set<number>();
  for (const version of versions) {
    if (seen.has(version.version_number)) return true;
    seen.add(version.version_number);
  }
  return false;
}

export function assertInternalRole(role: string): role is InternalRole {
  return ["owner", "administrator", "sales_manager", "salesperson", "designer", "finance"].includes(role);
}

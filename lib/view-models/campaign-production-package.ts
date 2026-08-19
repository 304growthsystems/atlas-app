import {
  PRODUCTION_MANIFEST_SCHEMA,
  normalizeProductionPackageSpecifications,
  productionPackagePath,
} from "@/lib/production-package";
import {
  CAMPAIGN_PRODUCTION_STATUSES,
  type CampaignProductionStatus,
} from "@/lib/view-models/campaign-production-readiness";

export type ProductionManifestArtwork = {
  sequence: number;
  role: string;
  path: string;
  media_type: "image/png" | "image/jpeg" | "image/webp" | "image/svg+xml" | "application/pdf";
  bytes: number;
};

export type ProductionManifest = {
  campaign: {
    name: string;
    territory: string;
    product_type: string;
    publication_date: string;
    print_deadline: string;
    mailing_quantity: number;
    slot_count: number;
  };
  production: {
    finished_width: string;
    finished_height: string;
    dimension_unit: "in" | "mm";
    bleed: string;
    safe_margin: string;
    printed_sides: number;
    color_mode: string;
    minimum_resolution_dpi: number;
    stock_substrate: string;
    finish_coating: string;
    output_profile: string | null;
    preferred_print_method: string | null;
    proof_type: string | null;
    quantity_tolerance_percent: string | null;
    notes: string | null;
  };
  release: { released_at: string };
  slots: Array<{
    sequence: number;
    label: string;
    section: string;
    advertiser_name: string;
    artwork: ProductionManifestArtwork[];
  }>;
};

export type CampaignProductionPackageRawRow = {
  campaign_id: string;
  campaign_status: CampaignProductionStatus;
  package_present: boolean;
  created_at: string | null;
  manifest_version: string | null;
  package_contents_json: ProductionManifest | null;
  asset_count: number | null;
  total_asset_bytes: string | null;
  package_integrity_verified: boolean | null;
  submission_present: boolean;
  submitted_at: string | null;
  submission_method: "email" | "printer_portal" | "secure_file_transfer" | "other" | null;
  printer_name: string | null;
  external_reference: string | null;
  submitted_by_display_name: string | null;
};

export type CampaignProductionPackageViewModel = {
  campaignId: string;
  campaignStatus: CampaignProductionStatus;
  package: {
    present: boolean;
    createdAt: string | null;
    createdAtDisplay: string | null;
    manifestVersion: string | null;
    assetCount: number | null;
    totalAssetBytes: string | null;
    manifest: ProductionManifest | null;
    integrityVerified: boolean | null;
  };
  submission: {
    present: boolean;
    submittedAt: string | null;
    submittedAtDisplay: string | null;
    method: CampaignProductionPackageRawRow["submission_method"];
    printerName: string | null;
    externalReference: string | null;
    submittedByDisplayName: string | null;
  };
};

export class CampaignProductionPackageValidationError extends Error {
  constructor() {
    super("CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE");
    this.name = "CampaignProductionPackageValidationError";
  }
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u;
const DATE = /^(\d{4})-(\d{2})-(\d{2})$/u;
const TIMESTAMP = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?(?:Z|[+-]\d{2}:\d{2})$/u;
const CONTROL_OR_HTML = /[<>\u0000-\u001f\u007f-\u009f]/u;
const ROLE = /^[a-z][a-z0-9_]{0,79}$/u;
const DOWNLOAD_STATUSES = new Set<CampaignProductionStatus>([
  "ready_for_print", "sent_to_printer", "mailed_or_published", "completed",
]);
const MIME_TYPES = new Set([
  "image/png", "image/jpeg", "image/webp", "image/svg+xml", "application/pdf",
]);
const ROW_KEYS = [
  "campaign_id", "campaign_status", "package_present", "created_at",
  "manifest_version", "package_contents_json", "asset_count", "total_asset_bytes",
  "package_integrity_verified", "submission_present", "submitted_at",
  "submission_method", "printer_name", "external_reference",
  "submitted_by_display_name",
] as const;
const SUBMISSION_METHODS = new Set([
  "email", "printer_portal", "secure_file_transfer", "other",
]);

function invalid(): never {
  throw new CampaignProductionPackageValidationError();
}

function exactObject<const K extends readonly string[]>(
  value: unknown,
  keys: K,
): Record<K[number], unknown> {
  if (!value || typeof value !== "object" || Array.isArray(value)) invalid();
  const prototype = Object.getPrototypeOf(value);
  if (prototype !== Object.prototype && prototype !== null) invalid();
  const ownKeys = Reflect.ownKeys(value);
  if (
    ownKeys.length !== keys.length
    || ownKeys.some((key) => typeof key !== "string")
    || !keys.every((key) => ownKeys.includes(key))
  ) invalid();
  for (const key of keys) {
    const descriptor = Object.getOwnPropertyDescriptor(value, key);
    if (
      !descriptor || !Object.hasOwn(descriptor, "value")
      || descriptor.get !== undefined || descriptor.set !== undefined
    ) invalid();
  }
  return value as Record<K[number], unknown>;
}

function exactText(value: unknown, maximum: number): string {
  if (
    typeof value !== "string" || value.length < 1
    || Array.from(value).length > maximum || value !== value.trim()
    || CONTROL_OR_HTML.test(value)
  ) invalid();
  return value;
}

function integer(value: unknown, minimum: number, maximum: number): number {
  if (!Number.isSafeInteger(value) || (value as number) < minimum || (value as number) > maximum) invalid();
  return value as number;
}

function canonicalDate(value: unknown): string {
  if (typeof value !== "string") invalid();
  const match = DATE.exec(value);
  if (!match) invalid();
  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  const date = new Date(Date.UTC(year, month - 1, day));
  if (
    date.getUTCFullYear() !== year || date.getUTCMonth() !== month - 1
    || date.getUTCDate() !== day
  ) invalid();
  return value;
}

function exactTimestamp(value: unknown): string {
  if (typeof value !== "string" || !TIMESTAMP.test(value) || !Number.isFinite(Date.parse(value))) invalid();
  return value;
}

function canonicalBigint(value: unknown, allowZero: boolean): string {
  if (typeof value === "number") {
    if (!Number.isSafeInteger(value)) invalid();
    value = String(value);
  }
  if (typeof value !== "string" || !/^(0|[1-9][0-9]*)$/u.test(value)) invalid();
  const parsed = BigInt(value);
  if (
    (!allowZero && parsed === BigInt(0))
    || parsed > BigInt("2621440000000")
  ) invalid();
  return value;
}

function validateManifest(value: unknown): {
  manifest: ProductionManifest;
  assetCount: number;
  totalBytes: bigint;
} {
  const root = exactObject(value, ["campaign", "production", "release", "slots"]);

  const campaign = exactObject(root.campaign, [
    "name", "territory", "product_type", "publication_date", "print_deadline",
    "mailing_quantity", "slot_count",
  ]);
  const validatedCampaign = {
    name: exactText(campaign.name, 160),
    territory: exactText(campaign.territory, 160),
    product_type: exactText(campaign.product_type, 100),
    publication_date: canonicalDate(campaign.publication_date),
    print_deadline: canonicalDate(campaign.print_deadline),
    mailing_quantity: integer(campaign.mailing_quantity, 0, 10_000_000),
    slot_count: integer(campaign.slot_count, 1, 500),
  };
  if (validatedCampaign.print_deadline > validatedCampaign.publication_date) invalid();

  const production = exactObject(root.production, [
    "finished_width", "finished_height", "dimension_unit", "bleed", "safe_margin",
    "printed_sides", "color_mode", "minimum_resolution_dpi", "stock_substrate",
    "finish_coating", "output_profile", "preferred_print_method", "proof_type",
    "quantity_tolerance_percent", "notes",
  ]);
  let normalized;
  try {
    normalized = normalizeProductionPackageSpecifications({
      finishedWidth: production.finished_width as string,
      finishedHeight: production.finished_height as string,
      dimensionUnit: production.dimension_unit as "in" | "mm",
      bleed: production.bleed as string,
      safeMargin: production.safe_margin as string,
      printedSides: production.printed_sides as number,
      colorMode: production.color_mode as string,
      minimumResolutionDpi: production.minimum_resolution_dpi as number,
      stockSubstrate: production.stock_substrate as string,
      finishCoating: production.finish_coating as string,
      outputProfile: production.output_profile as string | null,
      preferredPrintMethod: production.preferred_print_method as string | null,
      proofType: production.proof_type as string | null,
      quantityTolerancePercent: production.quantity_tolerance_percent as string | null,
      productionNotes: production.notes as string | null,
    });
  } catch {
    invalid();
  }
  const validatedProduction: ProductionManifest["production"] = {
    finished_width: normalized.finishedWidth,
    finished_height: normalized.finishedHeight,
    dimension_unit: normalized.dimensionUnit,
    bleed: normalized.bleed,
    safe_margin: normalized.safeMargin,
    printed_sides: normalized.printedSides,
    color_mode: normalized.colorMode,
    minimum_resolution_dpi: normalized.minimumResolutionDpi,
    stock_substrate: normalized.stockSubstrate,
    finish_coating: normalized.finishCoating,
    output_profile: normalized.outputProfile,
    preferred_print_method: normalized.preferredPrintMethod,
    proof_type: normalized.proofType,
    quantity_tolerance_percent: normalized.quantityTolerancePercent,
    notes: normalized.productionNotes,
  };
  for (const key of Object.keys(validatedProduction) as Array<keyof typeof validatedProduction>) {
    if (validatedProduction[key] !== production[key]) invalid();
  }

  const release = exactObject(root.release, ["released_at"]);
  const validatedRelease = { released_at: exactTimestamp(release.released_at) };
  if (!Array.isArray(root.slots) || root.slots.length !== validatedCampaign.slot_count) invalid();

  const paths = new Set<string>();
  let assetCount = 0;
  let totalBytes = BigInt(0);
  const slots: ProductionManifest["slots"] = root.slots.map((slotValue, slotIndex) => {
    const slot = exactObject(slotValue, ["sequence", "label", "section", "advertiser_name", "artwork"]);
    const sequence = integer(slot.sequence, 1, 500);
    if (sequence !== slotIndex + 1 || !Array.isArray(slot.artwork) || slot.artwork.length < 1 || slot.artwork.length > 50) invalid();
    const label = exactText(slot.label, 100);
    const artwork = slot.artwork.map((assetValue, assetIndex) => {
      const asset = exactObject(assetValue, ["sequence", "role", "path", "media_type", "bytes"]);
      const assetSequence = integer(asset.sequence, 1, 50);
      const role = typeof asset.role === "string" && ROLE.test(asset.role) ? asset.role : invalid();
      const mediaType = typeof asset.media_type === "string" && MIME_TYPES.has(asset.media_type)
        ? asset.media_type as ProductionManifestArtwork["media_type"]
        : invalid();
      const bytes = integer(asset.bytes, 1, 104_857_600);
      const path = typeof asset.path === "string" ? asset.path : invalid();
      if (
        assetSequence !== assetIndex + 1
        || path !== productionPackagePath(sequence, label, assetSequence, role, mediaType)
        || paths.has(path)
      ) invalid();
      paths.add(path);
      assetCount += 1;
      if (assetCount > 25_000) invalid();
      totalBytes += BigInt(bytes);
      return { sequence: assetSequence, role, path, media_type: mediaType, bytes };
    });
    return {
      sequence,
      label,
      section: exactText(slot.section, 100),
      advertiser_name: exactText(slot.advertiser_name, 160),
      artwork,
    };
  });

  return {
    manifest: {
      campaign: validatedCampaign,
      production: validatedProduction,
      release: validatedRelease,
      slots,
    },
    assetCount,
    totalBytes,
  };
}

export function validateCampaignProductionPackageResult(
  value: unknown,
  expectedCampaignId: string,
): CampaignProductionPackageRawRow {
  if (!UUID.test(expectedCampaignId)) invalid();
  const row = exactObject(value, ROW_KEYS);
  if (
    row.campaign_id !== expectedCampaignId
    || typeof row.campaign_status !== "string"
    || !(CAMPAIGN_PRODUCTION_STATUSES as readonly string[]).includes(row.campaign_status)
    || !DOWNLOAD_STATUSES.has(row.campaign_status as CampaignProductionStatus)
    || typeof row.package_present !== "boolean"
  ) invalid();

  if (!row.package_present) {
    if (
      row.created_at !== null || row.manifest_version !== null
      || row.package_contents_json !== null || row.asset_count !== null
      || row.total_asset_bytes !== null || row.package_integrity_verified !== null
      || row.submission_present !== false || row.submitted_at !== null
      || row.submission_method !== null || row.printer_name !== null
      || row.external_reference !== null || row.submitted_by_display_name !== null
      || row.campaign_status !== "ready_for_print"
    ) invalid();
    return {
      campaign_id: expectedCampaignId,
      campaign_status: row.campaign_status as CampaignProductionStatus,
      package_present: false,
      created_at: null,
      manifest_version: null,
      package_contents_json: null,
      asset_count: null,
      total_asset_bytes: null,
      package_integrity_verified: null,
      submission_present: false,
      submitted_at: null,
      submission_method: null,
      printer_name: null,
      external_reference: null,
      submitted_by_display_name: null,
    };
  }

  const createdAt = exactTimestamp(row.created_at);
  if (row.manifest_version !== PRODUCTION_MANIFEST_SCHEMA) invalid();
  const assetCount = integer(row.asset_count, 1, 25_000);
  const totalAssetBytes = canonicalBigint(row.total_asset_bytes, false);
  const validated = validateManifest(row.package_contents_json);
  if (
    validated.assetCount !== assetCount
    || validated.totalBytes !== BigInt(totalAssetBytes)
    || typeof row.package_integrity_verified !== "boolean"
    || typeof row.submission_present !== "boolean"
  ) invalid();

  let submittedAt: string | null = null;
  let submissionMethod: CampaignProductionPackageRawRow["submission_method"] = null;
  let printerName: string | null = null;
  let externalReference: string | null = null;
  let submittedByDisplayName: string | null = null;
  if (row.submission_present) {
    submittedAt = exactTimestamp(row.submitted_at);
    submissionMethod = typeof row.submission_method === "string"
      && SUBMISSION_METHODS.has(row.submission_method)
      ? row.submission_method as NonNullable<CampaignProductionPackageRawRow["submission_method"]>
      : invalid();
    printerName = exactText(row.printer_name, 160);
    externalReference = row.external_reference === null
      ? null : exactText(row.external_reference, 200);
    submittedByDisplayName = exactText(row.submitted_by_display_name, 160);
    if (row.campaign_status === "ready_for_print") invalid();
  } else if (
    row.submitted_at !== null || row.submission_method !== null
    || row.printer_name !== null || row.external_reference !== null
    || row.submitted_by_display_name !== null
    || row.campaign_status !== "ready_for_print"
  ) invalid();

  return {
    campaign_id: expectedCampaignId,
    campaign_status: row.campaign_status as CampaignProductionStatus,
    package_present: true,
    created_at: createdAt,
    manifest_version: PRODUCTION_MANIFEST_SCHEMA,
    package_contents_json: validated.manifest,
    asset_count: assetCount,
    total_asset_bytes: totalAssetBytes,
    package_integrity_verified: row.package_integrity_verified,
    submission_present: row.submission_present,
    submitted_at: submittedAt,
    submission_method: submissionMethod,
    printer_name: printerName,
    external_reference: externalReference,
    submitted_by_display_name: submittedByDisplayName,
  };
}

const UTC_MONTHS = [
  "Jan", "Feb", "Mar", "Apr", "May", "Jun",
  "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
] as const;

function timestampDisplay(timestamp: string): string {
  const date = new Date(timestamp);
  const hour = date.getUTCHours();
  return `${UTC_MONTHS[date.getUTCMonth()]} ${date.getUTCDate()}, ${date.getUTCFullYear()}, ${hour % 12 || 12}:${String(date.getUTCMinutes()).padStart(2, "0")} ${hour < 12 ? "AM" : "PM"} UTC`;
}

export function buildCampaignProductionPackageViewModel(
  row: CampaignProductionPackageRawRow,
): CampaignProductionPackageViewModel {
  const createdAt = row.created_at === null ? null : new Date(row.created_at).toISOString();
  const submittedAt = row.submitted_at === null ? null : new Date(row.submitted_at).toISOString();
  return {
    campaignId: row.campaign_id,
    campaignStatus: row.campaign_status,
    package: {
      present: row.package_present,
      createdAt,
      createdAtDisplay: createdAt === null ? null : timestampDisplay(createdAt),
      manifestVersion: row.manifest_version,
      assetCount: row.asset_count,
      totalAssetBytes: row.total_asset_bytes,
      manifest: row.package_contents_json,
      integrityVerified: row.package_integrity_verified,
    },
    submission: {
      present: row.submission_present,
      submittedAt,
      submittedAtDisplay: submittedAt === null ? null : timestampDisplay(submittedAt),
      method: row.submission_method,
      printerName: row.printer_name,
      externalReference: row.external_reference,
      submittedByDisplayName: row.submitted_by_display_name,
    },
  };
}

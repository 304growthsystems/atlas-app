import {
  PRODUCTION_MANIFEST_SCHEMA,
  normalizeProductionPackageSpecifications,
  productionManifestDigest,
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
  sha256: string;
};

export type ProductionManifest = {
  schema: typeof PRODUCTION_MANIFEST_SCHEMA;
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
  manifest_json: ProductionManifest | null;
  manifest_sha256_checksum: string | null;
  package_fingerprint_sha256_checksum: string | null;
  asset_count: number | null;
  total_asset_bytes: string | null;
};

export type CampaignProductionPackageViewModel = {
  campaignId: string;
  campaignStatus: CampaignProductionStatus;
  package: {
    present: boolean;
    createdAt: string | null;
    createdAtDisplay: string | null;
    manifestVersion: string | null;
    manifestSha256: string | null;
    packageFingerprintSha256: string | null;
    assetCount: number | null;
    totalAssetBytes: string | null;
    manifest: ProductionManifest | null;
  };
};

export class CampaignProductionPackageValidationError extends Error {
  constructor() {
    super("CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE");
    this.name = "CampaignProductionPackageValidationError";
  }
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u;
const DIGEST = /^[0-9a-f]{64}$/u;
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
  "manifest_version", "manifest_json", "manifest_sha256_checksum",
  "package_fingerprint_sha256_checksum", "asset_count", "total_asset_bytes",
] as const;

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
  const root = exactObject(value, ["schema", "campaign", "production", "release", "slots"]);
  if (root.schema !== PRODUCTION_MANIFEST_SCHEMA) invalid();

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
      const asset = exactObject(assetValue, ["sequence", "role", "path", "media_type", "bytes", "sha256"]);
      const assetSequence = integer(asset.sequence, 1, 50);
      const role = typeof asset.role === "string" && ROLE.test(asset.role) ? asset.role : invalid();
      const mediaType = typeof asset.media_type === "string" && MIME_TYPES.has(asset.media_type)
        ? asset.media_type as ProductionManifestArtwork["media_type"]
        : invalid();
      const bytes = integer(asset.bytes, 1, 104_857_600);
      const path = typeof asset.path === "string" ? asset.path : invalid();
      const sha256 = typeof asset.sha256 === "string" && DIGEST.test(asset.sha256)
        ? asset.sha256 : invalid();
      if (
        assetSequence !== assetIndex + 1
        || path !== productionPackagePath(sequence, label, assetSequence, role, mediaType)
        || paths.has(path)
      ) invalid();
      paths.add(path);
      assetCount += 1;
      if (assetCount > 25_000) invalid();
      totalBytes += BigInt(bytes);
      return { sequence: assetSequence, role, path, media_type: mediaType, bytes, sha256 };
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
      schema: PRODUCTION_MANIFEST_SCHEMA,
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
    if (ROW_KEYS.slice(3).some((key) => row[key] !== null)) invalid();
    return {
      campaign_id: expectedCampaignId,
      campaign_status: row.campaign_status as CampaignProductionStatus,
      package_present: false,
      created_at: null,
      manifest_version: null,
      manifest_json: null,
      manifest_sha256_checksum: null,
      package_fingerprint_sha256_checksum: null,
      asset_count: null,
      total_asset_bytes: null,
    };
  }

  const createdAt = exactTimestamp(row.created_at);
  if (row.manifest_version !== PRODUCTION_MANIFEST_SCHEMA) invalid();
  const manifestSha256 = typeof row.manifest_sha256_checksum === "string" && DIGEST.test(row.manifest_sha256_checksum)
    ? row.manifest_sha256_checksum : invalid();
  const packageFingerprint = typeof row.package_fingerprint_sha256_checksum === "string"
    && DIGEST.test(row.package_fingerprint_sha256_checksum)
    ? row.package_fingerprint_sha256_checksum : invalid();
  const assetCount = integer(row.asset_count, 1, 25_000);
  const totalAssetBytes = canonicalBigint(row.total_asset_bytes, false);
  const validated = validateManifest(row.manifest_json);
  if (
    validated.assetCount !== assetCount
    || validated.totalBytes !== BigInt(totalAssetBytes)
    || productionManifestDigest(validated.manifest) !== manifestSha256
  ) invalid();

  return {
    campaign_id: expectedCampaignId,
    campaign_status: row.campaign_status as CampaignProductionStatus,
    package_present: true,
    created_at: createdAt,
    manifest_version: PRODUCTION_MANIFEST_SCHEMA,
    manifest_json: validated.manifest,
    manifest_sha256_checksum: manifestSha256,
    package_fingerprint_sha256_checksum: packageFingerprint,
    asset_count: assetCount,
    total_asset_bytes: totalAssetBytes,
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
  return {
    campaignId: row.campaign_id,
    campaignStatus: row.campaign_status,
    package: {
      present: row.package_present,
      createdAt,
      createdAtDisplay: createdAt === null ? null : timestampDisplay(createdAt),
      manifestVersion: row.manifest_version,
      manifestSha256: row.manifest_sha256_checksum,
      packageFingerprintSha256: row.package_fingerprint_sha256_checksum,
      assetCount: row.asset_count,
      totalAssetBytes: row.total_asset_bytes,
      manifest: row.manifest_json,
    },
  };
}

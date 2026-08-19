import "server-only";

import { createHash } from "node:crypto";
import { getCurrentContext } from "@/lib/auth";
import { createStorageAdminClient } from "@/lib/supabase/storage-admin";

export const PRODUCTION_MANIFEST_SCHEMA = "atlas.production-manifest.v1" as const;

export type ProductionPackageSpecificationsInput = {
  finishedWidth: string;
  finishedHeight: string;
  dimensionUnit: "in" | "mm";
  bleed: string;
  safeMargin: string;
  printedSides: number;
  colorMode: string;
  minimumResolutionDpi: number;
  stockSubstrate: string;
  finishCoating: string;
  outputProfile?: string | null;
  preferredPrintMethod?: string | null;
  proofType?: string | null;
  quantityTolerancePercent?: string | null;
  productionNotes?: string | null;
};

export type NormalizedProductionPackageSpecifications = {
  finishedWidth: string;
  finishedHeight: string;
  dimensionUnit: "in" | "mm";
  bleed: string;
  safeMargin: string;
  printedSides: number;
  colorMode: string;
  minimumResolutionDpi: number;
  stockSubstrate: string;
  finishCoating: string;
  outputProfile: string | null;
  preferredPrintMethod: string | null;
  proofType: string | null;
  quantityTolerancePercent: string | null;
  productionNotes: string | null;
};

export type PrepareProductionPackageInput = {
  campaignId: string;
  operationId: string;
  specifications: ProductionPackageSpecificationsInput;
};

export type ProductionPackageResult = {
  campaignId: string;
  productionPackageId: string;
  createdAt: string;
  assetCount: number;
  totalAssetBytes: string;
  manifestSha256Checksum: string;
  packageFingerprintSha256Checksum: string;
  replayed: boolean;
};

const SAFE_FAILURES = new Set([
  "AUTH_REQUIRED",
  "CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID",
  "CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED",
  "CAMPAIGN_NOT_FOUND",
  "CAMPAIGN_PRODUCTION_RELEASE_REQUIRED",
  "CAMPAIGN_PRODUCTION_PACKAGE_SOURCE_STATUS_INVALID",
  "CAMPAIGN_PRODUCTION_PACKAGE_ALREADY_EXISTS",
  "CAMPAIGN_PRODUCTION_PACKAGE_OPERATION_CONFLICT",
  "CAMPAIGN_PRODUCTION_PACKAGE_ARTWORK_MISMATCH",
  "CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH",
  "CAMPAIGN_PRODUCTION_PACKAGE_CONCURRENT_STATE_CHANGE",
  "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
  "CAMPAIGN_PRODUCTION_PACKAGE_SPECIFICATIONS_INVALID",
]);

export class ProductionPackageError extends Error {
  constructor(token: string) {
    super(token);
    this.name = "ProductionPackageError";
  }
}

function invalidSpecifications(): never {
  throw new ProductionPackageError(
    "CAMPAIGN_PRODUCTION_PACKAGE_SPECIFICATIONS_INVALID",
  );
}

function canonicalDecimal(
  value: unknown,
  options: { allowZero: boolean; maximumScaled: bigint },
): string {
  if (typeof value !== "string" || value.length === 0) invalidSpecifications();
  const match = /^(0|[1-9][0-9]*)(?:\.([0-9]{1,3}))?$/.exec(value);
  if (!match) invalidSpecifications();

  const fraction = (match[2] ?? "").padEnd(3, "0");
  const scaled = BigInt(match[1]) * BigInt(1000) + BigInt(fraction || "0");
  if ((!options.allowZero && scaled === BigInt(0)) || scaled > options.maximumScaled) {
    invalidSpecifications();
  }

  const canonicalFraction = (match[2] ?? "").replace(/0+$/, "");
  return canonicalFraction.length > 0
    ? `${match[1]}.${canonicalFraction}`
    : match[1];
}

const CONTROL_CHARACTERS = /[\u0000-\u001f\u007f-\u009f]/u;
const HTML_DELIMITERS = /[<>]/u;

function characterLength(value: string): number {
  return Array.from(value).length;
}

function normalizedText(
  value: unknown,
  maximum: number,
  optional: boolean,
): string | null {
  if (value === null || value === undefined) {
    if (optional) return null;
    invalidSpecifications();
  }
  if (typeof value !== "string") invalidSpecifications();
  const normalized = value.normalize("NFKC").trim();
  if (optional && normalized.length === 0) return null;
  if (
    normalized.length === 0
    || characterLength(normalized) > maximum
    || CONTROL_CHARACTERS.test(normalized)
    || HTML_DELIMITERS.test(normalized)
  ) {
    invalidSpecifications();
  }
  return normalized;
}

function boundedInteger(value: unknown, minimum: number, maximum: number): number {
  if (!Number.isSafeInteger(value) || (value as number) < minimum || (value as number) > maximum) {
    invalidSpecifications();
  }
  return value as number;
}

export function normalizeProductionPackageSpecifications(
  input: ProductionPackageSpecificationsInput,
): NormalizedProductionPackageSpecifications {
  if (!input || typeof input !== "object") invalidSpecifications();
  if (input.dimensionUnit !== "in" && input.dimensionUnit !== "mm") {
    invalidSpecifications();
  }

  const quantityTolerance = input.quantityTolerancePercent == null
    || (typeof input.quantityTolerancePercent === "string"
      && input.quantityTolerancePercent.trim().length === 0)
    ? null
    : canonicalDecimal(input.quantityTolerancePercent, {
      allowZero: true,
      maximumScaled: BigInt(100_000),
    });

  return {
    finishedWidth: canonicalDecimal(input.finishedWidth, {
      allowZero: false,
      maximumScaled: BigInt(1_000_000),
    }),
    finishedHeight: canonicalDecimal(input.finishedHeight, {
      allowZero: false,
      maximumScaled: BigInt(1_000_000),
    }),
    dimensionUnit: input.dimensionUnit,
    bleed: canonicalDecimal(input.bleed, {
      allowZero: true,
      maximumScaled: BigInt(100_000),
    }),
    safeMargin: canonicalDecimal(input.safeMargin, {
      allowZero: true,
      maximumScaled: BigInt(100_000),
    }),
    printedSides: boundedInteger(input.printedSides, 1, 16),
    colorMode: normalizedText(input.colorMode, 60, false)!,
    minimumResolutionDpi: boundedInteger(input.minimumResolutionDpi, 72, 2400),
    stockSubstrate: normalizedText(input.stockSubstrate, 200, false)!,
    finishCoating: normalizedText(input.finishCoating, 160, false)!,
    outputProfile: normalizedText(input.outputProfile, 160, true),
    preferredPrintMethod: normalizedText(input.preferredPrintMethod, 100, true),
    proofType: normalizedText(input.proofType, 100, true),
    quantityTolerancePercent: quantityTolerance,
    productionNotes: normalizedText(input.productionNotes, 1000, true),
  };
}

export function canonicalJson(value: unknown): string {
  if (value === null || typeof value === "boolean" || typeof value === "string") {
    return JSON.stringify(value);
  }
  if (typeof value === "number") {
    if (!Number.isSafeInteger(value)) {
      throw new ProductionPackageError(
        "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
      );
    }
    return JSON.stringify(value);
  }
  if (Array.isArray(value)) {
    return `[${value.map(canonicalJson).join(",")}]`;
  }
  if (typeof value === "object" && value !== null) {
    const record = value as Record<string, unknown>;
    const keys = Object.keys(record).sort();
    if (keys.some((key) => record[key] === undefined)) {
      throw new ProductionPackageError(
        "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
      );
    }
    return `{${keys.map((key) => `${JSON.stringify(key)}:${canonicalJson(record[key])}`).join(",")}}`;
  }
  throw new ProductionPackageError(
    "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
  );
}

export function sha256Hex(bytes: string | Uint8Array): string {
  return createHash("sha256").update(bytes).digest("hex");
}

const MIME_EXTENSIONS = {
  "image/png": "png",
  "image/jpeg": "jpg",
  "image/webp": "webp",
  "image/svg+xml": "svg",
  "application/pdf": "pdf",
} as const;

export function extensionForProductionMimeType(mimeType: string): string {
  const extension = MIME_EXTENSIONS[mimeType as keyof typeof MIME_EXTENSIONS];
  if (!extension) {
    throw new ProductionPackageError(
      "CAMPAIGN_PRODUCTION_PACKAGE_ARTWORK_MISMATCH",
    );
  }
  return extension;
}

const WINDOWS_RESERVED = /^(?:con|prn|aux|nul|com[1-9]|lpt[1-9])$/u;

export function safeProductionPathComponent(value: string, fallback: string): string {
  let component = value
    .normalize("NFKC")
    .toLowerCase()
    .replace(/[^a-z0-9]+/gu, "-")
    .replace(/^-+|-+$/gu, "")
    .slice(0, 60)
    .replace(/-+$/gu, "");
  if (component.length === 0) component = fallback;
  if (WINDOWS_RESERVED.test(component)) component = `safe-${component}`;
  return component;
}

export function productionPackagePath(
  slotSequence: number,
  slotIdentifier: string,
  assetSequence: number,
  assetRole: string,
  mimeType: string,
): string {
  if (
    !Number.isInteger(slotSequence) || slotSequence < 1 || slotSequence > 500
    || !Number.isInteger(assetSequence) || assetSequence < 1 || assetSequence > 50
  ) {
    throw new ProductionPackageError(
      "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
    );
  }
  const slotNumber = String(slotSequence).padStart(3, "0");
  const assetNumber = String(assetSequence).padStart(2, "0");
  const safeSlot = safeProductionPathComponent(slotIdentifier, `slot-${slotNumber}`);
  const safeRole = safeProductionPathComponent(assetRole, `asset-${assetNumber}`);
  return `artwork/slot-${slotNumber}-${safeSlot}/${assetNumber}-${safeRole}.${extensionForProductionMimeType(mimeType)}`;
}

type SourceAsset = {
  source_artwork_asset_id: string;
  asset_role: string;
  mime_type: string;
  byte_size: string;
  storage_bucket: string;
  storage_object_path: string;
  storage_object_id: string;
  storage_object_version: string;
  asset_sequence: number;
};

type SourceSlot = {
  source_campaign_slot_id: string;
  identifier: string;
  side_or_section: string;
  slot_sequence: number;
  advertiser_name: string;
  assets: SourceAsset[];
};

type ProductionSource = {
  campaign: {
    campaign_id: string;
    name: string;
    territory: string;
    product_type: string;
    publication_date: string;
    print_deadline: string;
    mailing_quantity: number;
    slot_count: number;
    production_release_id: string;
    released_at: string;
  };
  slots: SourceSlot[];
};

export type HashedProductionAsset = {
  sourceArtworkAssetId: string;
  storageObjectId: string;
  storageObjectVersion: string;
  slotSequence: number;
  assetSequence: number;
  packagePath: string;
  mimeType: string;
  byteSize: string;
  sha256Checksum: string;
  advertiserName: string;
  assetRole: string;
};

export type ProductionObjectDownloader = (
  bucket: string,
  path: string,
) => Promise<Blob>;

function assertSource(source: unknown): asserts source is ProductionSource {
  const candidate = source as Partial<ProductionSource> | null;
  if (
    !candidate || typeof candidate !== "object" || !candidate.campaign
    || !Array.isArray(candidate.slots) || candidate.slots.length < 1
    || candidate.campaign.slot_count !== candidate.slots.length
  ) {
    throw new ProductionPackageError(
      "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
    );
  }
  for (const [slotIndex, slot] of candidate.slots.entries()) {
    if (
      slot.slot_sequence !== slotIndex + 1 || !Array.isArray(slot.assets)
      || slot.assets.length < 1
    ) {
      throw new ProductionPackageError(
        "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
      );
    }
    for (const [assetIndex, asset] of slot.assets.entries()) {
      if (
        asset.asset_sequence !== assetIndex + 1
        || !/^[1-9][0-9]*$/u.test(asset.byte_size)
        || typeof asset.storage_object_id !== "string"
        || typeof asset.storage_object_version !== "string"
      ) {
        throw new ProductionPackageError(
          "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
        );
      }
    }
  }
}

export async function hashProductionSourceAssetsSequentially(
  source: unknown,
  download: ProductionObjectDownloader,
): Promise<HashedProductionAsset[]> {
  assertSource(source);
  const hashed: HashedProductionAsset[] = [];

  for (const slot of source.slots) {
    for (const asset of slot.assets) {
      let blob: Blob;
      try {
        blob = await download(asset.storage_bucket, asset.storage_object_path);
      } catch {
        throw new ProductionPackageError(
          "CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH",
        );
      }
      if (!(blob instanceof Blob)) {
        throw new ProductionPackageError(
          "CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH",
        );
      }
      // Supabase Storage currently materializes one response as a Blob. Hash its
      // stream immediately and retain no other asset Blob, so memory is bounded
      // to one source object rather than the complete Campaign package.
      const expectedBytes = BigInt(asset.byte_size);
      if (
        expectedBytes < BigInt(1) || expectedBytes > BigInt(104_857_600)
        || BigInt(blob.size) !== expectedBytes
        || blob.type.toLowerCase() !== asset.mime_type
      ) {
        throw new ProductionPackageError(
          "CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH",
        );
      }

      const hash = createHash("sha256");
      let downloadedBytes = BigInt(0);
      const reader = blob.stream().getReader();
      try {
        while (true) {
          const chunk = await reader.read();
          if (chunk.done) break;
          downloadedBytes += BigInt(chunk.value.byteLength);
          if (downloadedBytes > expectedBytes) {
            throw new ProductionPackageError(
              "CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH",
            );
          }
          hash.update(chunk.value);
        }
      } catch (error) {
        if (error instanceof ProductionPackageError) throw error;
        throw new ProductionPackageError(
          "CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH",
        );
      } finally {
        reader.releaseLock();
      }
      if (downloadedBytes !== expectedBytes) {
        throw new ProductionPackageError(
          "CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH",
        );
      }

      hashed.push({
        sourceArtworkAssetId: asset.source_artwork_asset_id,
        storageObjectId: asset.storage_object_id,
        storageObjectVersion: asset.storage_object_version,
        slotSequence: slot.slot_sequence,
        assetSequence: asset.asset_sequence,
        packagePath: productionPackagePath(
          slot.slot_sequence,
          slot.identifier,
          asset.asset_sequence,
          asset.asset_role,
          asset.mime_type,
        ),
        mimeType: asset.mime_type,
        byteSize: asset.byte_size,
        sha256Checksum: hash.digest("hex"),
        advertiserName: slot.advertiser_name,
        assetRole: asset.asset_role,
      });
    }
  }
  return hashed;
}

export function buildProductionManifest(
  source: unknown,
  specifications: NormalizedProductionPackageSpecifications,
  assets: HashedProductionAsset[],
): Record<string, unknown> {
  assertSource(source);
  let assetIndex = 0;
  const slots = source.slots.map((slot) => ({
    sequence: slot.slot_sequence,
    label: slot.identifier,
    section: slot.side_or_section,
    advertiser_name: slot.advertiser_name,
    artwork: slot.assets.map((sourceAsset) => {
      const asset = assets[assetIndex++];
      if (
        !asset || asset.sourceArtworkAssetId !== sourceAsset.source_artwork_asset_id
        || asset.slotSequence !== slot.slot_sequence
        || asset.assetSequence !== sourceAsset.asset_sequence
      ) {
        throw new ProductionPackageError(
          "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
        );
      }
      return {
        sequence: asset.assetSequence,
        role: asset.assetRole,
        path: asset.packagePath,
        media_type: asset.mimeType,
        bytes: Number(asset.byteSize),
        sha256: asset.sha256Checksum,
      };
    }),
  }));
  if (assetIndex !== assets.length) {
    throw new ProductionPackageError(
      "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
    );
  }

  return {
    schema: PRODUCTION_MANIFEST_SCHEMA,
    campaign: {
      name: source.campaign.name,
      territory: source.campaign.territory,
      product_type: source.campaign.product_type,
      publication_date: source.campaign.publication_date,
      print_deadline: source.campaign.print_deadline,
      mailing_quantity: source.campaign.mailing_quantity,
      slot_count: source.campaign.slot_count,
    },
    production: {
      finished_width: specifications.finishedWidth,
      finished_height: specifications.finishedHeight,
      dimension_unit: specifications.dimensionUnit,
      bleed: specifications.bleed,
      safe_margin: specifications.safeMargin,
      printed_sides: specifications.printedSides,
      color_mode: specifications.colorMode,
      minimum_resolution_dpi: specifications.minimumResolutionDpi,
      stock_substrate: specifications.stockSubstrate,
      finish_coating: specifications.finishCoating,
      output_profile: specifications.outputProfile,
      preferred_print_method: specifications.preferredPrintMethod,
      proof_type: specifications.proofType,
      quantity_tolerance_percent: specifications.quantityTolerancePercent,
      notes: specifications.productionNotes,
    },
    release: { released_at: source.campaign.released_at },
    slots,
  };
}

export function productionSpecificationsFingerprint(
  campaignId: string,
  production: unknown,
): string {
  return sha256Hex(canonicalJson({ campaign_id: campaignId, production }));
}

export function productionManifestDigest(manifest: unknown): string {
  return sha256Hex(canonicalJson(manifest));
}

export function productionPackageFingerprint(
  manifestSha256: string,
  assets: HashedProductionAsset[],
): string {
  return sha256Hex(canonicalJson({
    manifest_sha256: manifestSha256,
    assets: assets.map((asset) => ({
      path: asset.packagePath,
      sha256: asset.sha256Checksum,
      storage_object_id: asset.storageObjectId,
      storage_object_version: asset.storageObjectVersion,
    })),
  }));
}

type ResolverRow = {
  replayed: boolean;
  production_package_id: string | null;
  created_at: string | null;
  asset_count: number | null;
  total_asset_bytes: number | string | null;
  manifest_sha256_checksum: string | null;
  package_fingerprint_sha256_checksum: string | null;
  manifest_json: Record<string, unknown> | null;
  source_json: unknown;
};

function safeDatabaseError(error: unknown): never {
  const message = typeof error === "object" && error !== null
    && "message" in error && typeof error.message === "string"
    ? error.message
    : "";
  const token = [...SAFE_FAILURES].find((failure) => message.includes(failure));
  throw new ProductionPackageError(
    token ?? "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
  );
}

function resultFromRow(row: Record<string, unknown>): ProductionPackageResult {
  if (
    typeof row.campaign_id !== "string"
    || typeof row.production_package_id !== "string"
    || typeof row.created_at !== "string"
    || typeof row.asset_count !== "number"
    || (typeof row.total_asset_bytes !== "string" && typeof row.total_asset_bytes !== "number")
    || typeof row.manifest_sha256_checksum !== "string"
    || typeof row.package_fingerprint_sha256_checksum !== "string"
    || typeof row.replayed !== "boolean"
  ) {
    throw new ProductionPackageError(
      "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
    );
  }
  return {
    campaignId: row.campaign_id,
    productionPackageId: row.production_package_id,
    createdAt: row.created_at,
    assetCount: row.asset_count,
    totalAssetBytes: String(row.total_asset_bytes),
    manifestSha256Checksum: row.manifest_sha256_checksum,
    packageFingerprintSha256Checksum: row.package_fingerprint_sha256_checksum,
    replayed: row.replayed,
  };
}

export async function prepareCampaignProductionPackage(
  input: PrepareProductionPackageInput,
): Promise<ProductionPackageResult> {
  const specifications = normalizeProductionPackageSpecifications(input.specifications);
  const context = await getCurrentContext();
  const admin = createStorageAdminClient();

  const resolved = await admin.rpc("resolve_campaign_production_package_source", {
    p_trusted_organization_id: context.organizationId,
    p_campaign_id: input.campaignId,
    p_operation_id: input.operationId,
    p_trusted_actor_user_id: context.user.id,
  });
  if (resolved.error) safeDatabaseError(resolved.error);
  const row = (resolved.data as ResolverRow[] | null)?.[0];
  if (!row) {
    throw new ProductionPackageError(
      "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
    );
  }

  const requestedProduction = {
    finished_width: specifications.finishedWidth,
    finished_height: specifications.finishedHeight,
    dimension_unit: specifications.dimensionUnit,
    bleed: specifications.bleed,
    safe_margin: specifications.safeMargin,
    printed_sides: specifications.printedSides,
    color_mode: specifications.colorMode,
    minimum_resolution_dpi: specifications.minimumResolutionDpi,
    stock_substrate: specifications.stockSubstrate,
    finish_coating: specifications.finishCoating,
    output_profile: specifications.outputProfile,
    preferred_print_method: specifications.preferredPrintMethod,
    proof_type: specifications.proofType,
    quantity_tolerance_percent: specifications.quantityTolerancePercent,
    notes: specifications.productionNotes,
  };
  const requestFingerprint = productionSpecificationsFingerprint(
    input.campaignId,
    requestedProduction,
  );

  if (row.replayed) {
    const storedProduction = row.manifest_json?.production;
    if (
      !row.manifest_json
      || productionSpecificationsFingerprint(input.campaignId, storedProduction)
        !== requestFingerprint
    ) {
      throw new ProductionPackageError(
        "CAMPAIGN_PRODUCTION_PACKAGE_OPERATION_CONFLICT",
      );
    }
    if (!row.source_json) {
      return resultFromRow({
        campaign_id: input.campaignId,
        production_package_id: row.production_package_id,
        created_at: row.created_at,
        asset_count: row.asset_count,
        total_asset_bytes: row.total_asset_bytes,
        manifest_sha256_checksum: row.manifest_sha256_checksum,
        package_fingerprint_sha256_checksum: row.package_fingerprint_sha256_checksum,
        replayed: true,
      });
    }
  }

  const assets = await hashProductionSourceAssetsSequentially(
    row.source_json,
    async (bucket, path) => {
      const downloaded = await admin.storage.from(bucket).download(path);
      if (downloaded.error || !downloaded.data) {
        throw downloaded.error ?? new Error("download failed");
      }
      return downloaded.data;
    },
  );
  const manifest = buildProductionManifest(row.source_json, specifications, assets);
  const manifestSha256 = productionManifestDigest(manifest);
  const packageFingerprint = productionPackageFingerprint(manifestSha256, assets);
  const preflight = assets.map((asset) => ({
    source_artwork_asset_id: asset.sourceArtworkAssetId,
    storage_object_id: asset.storageObjectId,
    storage_object_version: asset.storageObjectVersion,
    slot_sequence: asset.slotSequence,
    asset_sequence: asset.assetSequence,
    package_path: asset.packagePath,
    mime_type: asset.mimeType,
    byte_size: asset.byteSize,
    sha256_checksum: asset.sha256Checksum,
    advertiser_name: asset.advertiserName,
  }));

  const finalized = await admin.rpc("finalize_campaign_production_package", {
    p_trusted_organization_id: context.organizationId,
    p_campaign_id: input.campaignId,
    p_operation_id: input.operationId,
    p_trusted_actor_user_id: context.user.id,
    p_manifest_json: manifest,
    p_manifest_sha256_checksum: manifestSha256,
    p_package_fingerprint_sha256_checksum: packageFingerprint,
    p_preflight_assets: preflight,
  });
  if (finalized.error) safeDatabaseError(finalized.error);
  const finalizedRow = (finalized.data as Record<string, unknown>[] | null)?.[0];
  if (!finalizedRow) {
    throw new ProductionPackageError(
      "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
    );
  }
  return resultFromRow(finalizedRow);
}

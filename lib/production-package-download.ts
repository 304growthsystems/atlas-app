import "server-only";

import { createHash } from "node:crypto";
import { getCurrentContext } from "@/lib/auth";
import { createClient } from "@/lib/supabase/server";
import { createStorageAdminClient } from "@/lib/supabase/storage-admin";

export type ProductionPackageDownloadFailure =
  | "AUTH_REQUIRED"
  | "CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID"
  | "CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED"
  | "CAMPAIGN_NOT_FOUND"
  | "CAMPAIGN_PRODUCTION_PACKAGE_REQUIRED"
  | "CAMPAIGN_PRODUCTION_PACKAGE_UNAVAILABLE"
  | "CAMPAIGN_PRODUCTION_PACKAGE_ASSET_NOT_FOUND"
  | "CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH"
  | "CAMPAIGN_PRODUCTION_PACKAGE_STALE"
  | "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE";

export class ProductionPackageDownloadError extends Error {
  constructor(public readonly code: ProductionPackageDownloadFailure) {
    super("PRODUCTION_PACKAGE_DOWNLOAD_FAILED");
    this.name = "ProductionPackageDownloadError";
  }
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u;
const DIGEST = /^[0-9a-f]{64}$/u;
const CANONICAL_SEQUENCE = /^[1-9][0-9]*$/u;
const PACKAGE_PATH = /^artwork\/slot-[0-9]{3}-[a-z0-9](?:[a-z0-9-]{0,59})\/[0-9]{2}-[a-z0-9](?:[a-z0-9-]{0,59})\.(?:png|jpg|webp|svg|pdf)$/u;
const SAFE_FAILURES = new Set<ProductionPackageDownloadFailure>([
  "AUTH_REQUIRED",
  "CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID",
  "CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED",
  "CAMPAIGN_NOT_FOUND",
  "CAMPAIGN_PRODUCTION_PACKAGE_REQUIRED",
  "CAMPAIGN_PRODUCTION_PACKAGE_UNAVAILABLE",
  "CAMPAIGN_PRODUCTION_PACKAGE_ASSET_NOT_FOUND",
  "CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH",
  "CAMPAIGN_PRODUCTION_PACKAGE_STALE",
  "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
]);
const MIME_TYPES = new Set([
  "image/png", "image/jpeg", "image/webp", "image/svg+xml", "application/pdf",
]);
const ROW_KEYS = [
  "package_path", "media_type", "byte_size", "sha256_checksum",
  "storage_bucket", "storage_path", "storage_object_id", "storage_object_version",
] as const;

export function isCanonicalCampaignUuid(value: unknown): value is string {
  return typeof value === "string" && UUID.test(value);
}

export function parseCanonicalPackageSequence(
  value: unknown,
  maximum: number,
): number | null {
  if (typeof value !== "string" || !CANONICAL_SEQUENCE.test(value)) return null;
  const parsed = Number(value);
  return Number.isSafeInteger(parsed) && parsed >= 1 && parsed <= maximum
    && String(parsed) === value
    ? parsed
    : null;
}

export async function requireProductionPackageRequestAuthentication(): Promise<void> {
  try {
    const client = await createClient();
    const { data, error } = await client.auth.getUser();
    if (error || !data.user) {
      throw new ProductionPackageDownloadError("AUTH_REQUIRED");
    }
  } catch (error) {
    if (error instanceof ProductionPackageDownloadError) throw error;
    throw new ProductionPackageDownloadError("AUTH_REQUIRED");
  }
}

function exactResolverRow(value: unknown) {
  if (!value || typeof value !== "object" || Array.isArray(value)) {
    throw new ProductionPackageDownloadError("CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE");
  }
  const prototype = Object.getPrototypeOf(value);
  const keys = Reflect.ownKeys(value);
  if (
    (prototype !== Object.prototype && prototype !== null)
    || keys.length !== ROW_KEYS.length
    || keys.some((key) => typeof key !== "string")
    || !ROW_KEYS.every((key) => keys.includes(key))
  ) {
    throw new ProductionPackageDownloadError("CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE");
  }
  for (const key of ROW_KEYS) {
    const descriptor = Object.getOwnPropertyDescriptor(value, key);
    if (!descriptor || !Object.hasOwn(descriptor, "value") || descriptor.get || descriptor.set) {
      throw new ProductionPackageDownloadError("CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE");
    }
  }
  const row = value as Record<(typeof ROW_KEYS)[number], unknown>;
  const bytes = typeof row.byte_size === "number"
    ? Number.isSafeInteger(row.byte_size) ? String(row.byte_size) : ""
    : row.byte_size;
  if (
    typeof row.package_path !== "string" || !PACKAGE_PATH.test(row.package_path)
    || typeof row.media_type !== "string" || !MIME_TYPES.has(row.media_type)
    || typeof bytes !== "string" || !/^[1-9][0-9]*$/u.test(bytes)
    || BigInt(bytes) > BigInt(104_857_600)
    || typeof row.sha256_checksum !== "string" || !DIGEST.test(row.sha256_checksum)
    || typeof row.storage_bucket !== "string" || row.storage_bucket.length < 1 || row.storage_bucket.length > 100
    || typeof row.storage_path !== "string" || row.storage_path.length < 1 || row.storage_path.length > 1024
    || /[\u0000-\u001f\u007f]/u.test(row.storage_bucket + row.storage_path)
    || typeof row.storage_object_id !== "string" || !UUID.test(row.storage_object_id)
    || typeof row.storage_object_version !== "string"
    || row.storage_object_version.length < 1 || row.storage_object_version.length > 255
    || row.storage_object_version !== row.storage_object_version.trim()
  ) {
    throw new ProductionPackageDownloadError("CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE");
  }
  return {
    packagePath: row.package_path,
    mediaType: row.media_type,
    byteSize: bytes,
    sha256: row.sha256_checksum,
    storageBucket: row.storage_bucket,
    storagePath: row.storage_path,
  };
}

function mapDependencyError(error: unknown): ProductionPackageDownloadError {
  const message = typeof error === "object" && error !== null
    && "message" in error && typeof error.message === "string"
    ? error.message
    : "";
  for (const token of SAFE_FAILURES) {
    if (message.includes(token)) return new ProductionPackageDownloadError(token);
  }
  return new ProductionPackageDownloadError(
    "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
  );
}

export type VerifiedProductionPackageAsset = {
  body: ReadableStream<Uint8Array>;
  packagePath: string;
  mediaType: string;
  byteSize: string;
};

export type VerifiedProductionPackageManifest = {
  manifest: unknown;
  manifestSha256: string;
};

export function productionManifestDownloadProjection(value: unknown): unknown {
  const root = exactResolverRowWithKeys(value, [
    "schema", "campaign", "production", "release", "slots",
  ] as const);
  if (root.schema !== "atlas.production-manifest.v1" || !Array.isArray(root.slots)) {
    throw new ProductionPackageDownloadError(
      "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
    );
  }
  const campaign = exactResolverRowWithKeys(root.campaign, [
    "name", "territory", "product_type", "publication_date", "print_deadline",
    "mailing_quantity", "slot_count",
  ] as const);
  const production = exactResolverRowWithKeys(root.production, [
    "finished_width", "finished_height", "dimension_unit", "bleed", "safe_margin",
    "printed_sides", "color_mode", "minimum_resolution_dpi", "stock_substrate",
    "finish_coating", "output_profile", "preferred_print_method", "proof_type",
    "quantity_tolerance_percent", "notes",
  ] as const);
  const release = exactResolverRowWithKeys(root.release, ["released_at"] as const);
  const slots = root.slots.map((slotValue) => {
    const slot = exactResolverRowWithKeys(slotValue, [
      "sequence", "label", "section", "advertiser_name", "artwork",
    ] as const);
    if (!Array.isArray(slot.artwork)) {
      throw new ProductionPackageDownloadError(
        "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
      );
    }
    return {
      sequence: slot.sequence,
      label: slot.label,
      section: slot.section,
      advertiser_name: slot.advertiser_name,
      artwork: slot.artwork.map((assetValue) => {
        const asset = exactResolverRowWithKeys(assetValue, [
          "sequence", "role", "path", "media_type", "bytes", "sha256",
        ] as const);
        if (typeof asset.sha256 !== "string" || !DIGEST.test(asset.sha256)) {
          throw new ProductionPackageDownloadError(
            "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
          );
        }
        return {
          sequence: asset.sequence,
          role: asset.role,
          path: asset.path,
          media_type: asset.media_type,
          bytes: asset.bytes,
        };
      }),
    };
  });
  return {
    schema: root.schema,
    campaign: { ...campaign },
    production: { ...production },
    release: { ...release },
    slots,
  };
}

export async function loadVerifiedProductionPackageManifest(
  campaignId: string,
): Promise<VerifiedProductionPackageManifest> {
  const context = await getCurrentContext();
  const admin = createStorageAdminClient();
  const resolved = await admin.rpc(
    "resolve_campaign_production_package_manifest_access",
    {
      p_org_id: context.organizationId,
      p_campaign_id: campaignId,
      p_actor_user_id: context.user.id,
    },
  );
  if (resolved.error) throw mapDependencyError(resolved.error);
  if (!Array.isArray(resolved.data) || resolved.data.length !== 1) {
    throw new ProductionPackageDownloadError(
      "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
    );
  }
  const row = exactResolverRowWithKeys(
    resolved.data[0],
    ["manifest_json", "manifest_sha256_checksum"] as const,
  );
  if (
    !row.manifest_json || typeof row.manifest_json !== "object"
    || Array.isArray(row.manifest_json)
    || typeof row.manifest_sha256_checksum !== "string"
    || !DIGEST.test(row.manifest_sha256_checksum)
  ) {
    throw new ProductionPackageDownloadError(
      "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
    );
  }
  return {
    manifest: row.manifest_json,
    manifestSha256: row.manifest_sha256_checksum,
  };
}

function exactResolverRowWithKeys<const K extends readonly string[]>(
  value: unknown,
  keys: K,
): Record<K[number], unknown> {
  if (!value || typeof value !== "object" || Array.isArray(value)) {
    throw new ProductionPackageDownloadError(
      "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
    );
  }
  const prototype = Object.getPrototypeOf(value);
  const ownKeys = Reflect.ownKeys(value);
  if (
    (prototype !== Object.prototype && prototype !== null)
    || ownKeys.length !== keys.length
    || ownKeys.some((key) => typeof key !== "string")
    || !keys.every((key) => ownKeys.includes(key))
  ) {
    throw new ProductionPackageDownloadError(
      "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
    );
  }
  for (const key of keys) {
    const descriptor = Object.getOwnPropertyDescriptor(value, key);
    if (!descriptor || !("value" in descriptor) || descriptor.get || descriptor.set) {
      throw new ProductionPackageDownloadError(
        "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
      );
    }
  }
  return value as Record<K[number], unknown>;
}

export async function loadVerifiedProductionPackageAsset(
  campaignId: string,
  slotSequence: number,
  assetSequence: number,
): Promise<VerifiedProductionPackageAsset> {
  // Resolution is intentionally performed immediately before Storage access.
  // No database lock spans the network download: cancellation committed before
  // resolution blocks the request, while an already-authorized in-flight
  // download may finish if cancellation commits afterward.
  const context = await getCurrentContext();
  const admin = createStorageAdminClient();
  const resolved = await admin.rpc("resolve_campaign_production_package_asset_access", {
    p_org_id: context.organizationId,
    p_campaign_id: campaignId,
    p_slot_sequence: slotSequence,
    p_asset_sequence: assetSequence,
    p_actor_user_id: context.user.id,
  });
  if (resolved.error) throw mapDependencyError(resolved.error);
  if (!Array.isArray(resolved.data) || resolved.data.length !== 1) {
    throw new ProductionPackageDownloadError("CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE");
  }
  const row = exactResolverRow(resolved.data[0]);

  let blob: Blob;
  try {
    const downloaded = await admin.storage.from(row.storageBucket).download(row.storagePath);
    if (downloaded.error || !(downloaded.data instanceof Blob)) {
      throw downloaded.error ?? new Error("invalid Storage response");
    }
    blob = downloaded.data;
  } catch {
    throw new ProductionPackageDownloadError(
      "CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH",
    );
  }

  const expectedBytes = BigInt(row.byteSize);
  if (
    BigInt(blob.size) !== expectedBytes
    || (blob.type.length > 0 && blob.type.toLowerCase().trim() !== row.mediaType)
  ) {
    throw new ProductionPackageDownloadError(
      "CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH",
    );
  }

  // Supabase materializes one reusable Blob. Hash exactly one Blob stream, then
  // return a fresh stream from that Blob. Runtime memory is bounded to one
  // accepted package asset (at most 100 MiB), never the complete package.
  const hash = createHash("sha256");
  const reader = blob.stream().getReader();
  let downloadedBytes = BigInt(0);
  try {
    while (true) {
      const chunk = await reader.read();
      if (chunk.done) break;
      downloadedBytes += BigInt(chunk.value.byteLength);
      if (downloadedBytes > expectedBytes) {
        throw new ProductionPackageDownloadError(
          "CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH",
        );
      }
      hash.update(chunk.value);
    }
  } catch (error) {
    if (error instanceof ProductionPackageDownloadError) throw error;
    throw new ProductionPackageDownloadError(
      "CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH",
    );
  } finally {
    reader.releaseLock();
  }
  if (downloadedBytes !== expectedBytes || hash.digest("hex") !== row.sha256) {
    throw new ProductionPackageDownloadError(
      "CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH",
    );
  }

  return {
    body: blob.stream(),
    packagePath: row.packagePath,
    mediaType: row.mediaType,
    byteSize: row.byteSize,
  };
}

export function isRedirectSignal(error: unknown): boolean {
  return typeof error === "object" && error !== null && "digest" in error
    && typeof error.digest === "string" && error.digest.startsWith("NEXT_REDIRECT;");
}

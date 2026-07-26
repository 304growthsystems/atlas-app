export const ARTWORK_ASSET_ACCESS_EXPIRES_IN_SECONDS = 60;

export const artworkAssetAccessModes = ["download", "inline"] as const;

export const inlineSafeArtworkMimeTypes = [
  "image/png",
  "image/jpeg",
  "image/webp",
  "application/pdf",
] as const;

export const acceptedArtworkAssetMimeTypes = [
  ...inlineSafeArtworkMimeTypes,
  "image/svg+xml",
] as const;

export type ArtworkAssetAccessMode =
  (typeof artworkAssetAccessModes)[number];

export function safeArtworkDownloadFilename(value: string): string {
  let cleaned = value
    .normalize("NFKC")
    .replace(/[\u0000-\u001f\u007f-\u009f/\\<>:"|?*;]/g, "_")
    .replace(/[^\p{L}\p{N} ._()!'+,@&=-]/gu, "_")
    .replace(/\s+/g, " ")
    .trim()
    .replace(/^[. ]+|[. ]+$/g, "");

  if (!cleaned || !/[\p{L}\p{N}]/u.test(cleaned)) return "artwork";

  const stem = cleaned.split(".")[0];
  if (/^(con|prn|aux|nul|com[1-9]|lpt[1-9])$/i.test(stem)) {
    cleaned = `_${cleaned}`;
  }

  const codePoints = Array.from(cleaned);
  if (codePoints.length <= 100) return cleaned;

  const extension = cleaned.match(/(?:\.[A-Za-z0-9]{1,10}){1,3}$/)?.[0] ?? "";
  const extensionLength = Array.from(extension).length;

  return `${codePoints.slice(0, 100 - extensionLength).join("")}${extension}`;
}

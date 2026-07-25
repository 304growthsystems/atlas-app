import { formatBytes, formatDateTime } from "@/lib/view-models/artwork";

export const ARTWORK_INTAKE_RECOVERY_STATUSES = [
  "reserved",
  "uploaded",
] as const;

export type ArtworkIntakeRecoveryStatus =
  (typeof ARTWORK_INTAKE_RECOVERY_STATUSES)[number];

export interface ArtworkAssetIntakeRecoveryRawRow {
  intake_id: string;
  placement_id: string;
  intake_status: ArtworkIntakeRecoveryStatus;
  asset_role: string;
  original_filename: string;
  expected_mime_type: string;
  expected_byte_size: number;
  created_at: string;
  expires_at: string;
  uploaded_at: string | null;
  created_by_current_membership: boolean;
  storage_object_present: boolean;
  can_retry_finalize: boolean;
  can_abandon: boolean;
}

export type ArtworkReservationPresentationState =
  | "active_object_present"
  | "active_object_missing"
  | "expired";

export interface ArtworkAssetIntakeRecoveryViewModel {
  intakeId: string;
  placementId: string;
  status: ArtworkIntakeRecoveryStatus;
  assetRoleLabel: string;
  originalFilename: string;
  expectedMimeType: string;
  expectedByteSizeLabel: string;
  createdAtLabel: string;
  expiresAtLabel: string;
  uploadedAtLabel: string | null;
  createdByCurrentMembership: boolean;
  storageObjectPresent: boolean;
  canRetryFinalize: boolean;
  canAbandon: boolean;
  reservationState: ArtworkReservationPresentationState | null;
}

export function buildArtworkAssetIntakeRecoveryViewModel(
  row: ArtworkAssetIntakeRecoveryRawRow,
  now = new Date(),
): ArtworkAssetIntakeRecoveryViewModel {
  const expiresAt = new Date(row.expires_at);
  const isExpired =
    Number.isNaN(expiresAt.getTime()) || expiresAt.getTime() <= now.getTime();
  const reservationState =
    row.intake_status === "uploaded"
      ? null
      : isExpired
        ? "expired"
        : row.storage_object_present
          ? "active_object_present"
          : "active_object_missing";

  return {
    intakeId: row.intake_id,
    placementId: row.placement_id,
    status: row.intake_status,
    assetRoleLabel: artworkAssetRoleLabel(row.asset_role),
    originalFilename: row.original_filename,
    expectedMimeType: row.expected_mime_type,
    expectedByteSizeLabel: formatBytes(row.expected_byte_size),
    createdAtLabel: formatDateTime(row.created_at),
    expiresAtLabel: formatDateTime(row.expires_at),
    uploadedAtLabel: row.uploaded_at
      ? formatDateTime(row.uploaded_at)
      : null,
    createdByCurrentMembership: row.created_by_current_membership,
    storageObjectPresent: row.storage_object_present,
    canRetryFinalize: row.can_retry_finalize,
    canAbandon: row.can_abandon,
    reservationState,
  };
}

export function artworkAssetRoleLabel(value: string): string {
  const words = value.split("_").filter(Boolean);
  if (!words.length) return "Artwork asset";
  const label = words.join(" ");
  return label.charAt(0).toUpperCase() + label.slice(1);
}

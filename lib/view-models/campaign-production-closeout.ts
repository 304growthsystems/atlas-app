const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const STATUSES = new Set(["sent_to_printer", "mailed_or_published", "completed"]);
const KINDS = new Set(["mailed", "published"]);

const ROW_KEYS = [
  "campaign_id", "campaign_status", "package_integrity_verified", "submission_present",
  "fulfillment_present", "fulfillment_kind", "occurred_at", "actual_quantity",
  "confirmation_source", "evidence_reference", "discrepancy_note",
  "recorded_by_display_name", "completion_present", "completed_at",
  "completed_by_display_name", "confirmed_placement_count", "completed_placement_count",
] as const;

export type CampaignProductionCloseoutRawRow = {
  campaign_id: string;
  campaign_status: "sent_to_printer" | "mailed_or_published" | "completed";
  package_integrity_verified: boolean;
  submission_present: boolean;
  fulfillment_present: boolean;
  fulfillment_kind: "mailed" | "published" | null;
  occurred_at: string | null;
  actual_quantity: number | null;
  confirmation_source: string | null;
  evidence_reference: string | null;
  discrepancy_note: string | null;
  recorded_by_display_name: string | null;
  completion_present: boolean;
  completed_at: string | null;
  completed_by_display_name: string | null;
  confirmed_placement_count: number;
  completed_placement_count: number;
};

export type CampaignProductionCloseoutViewModel = {
  campaignId: string;
  campaignStatus: CampaignProductionCloseoutRawRow["campaign_status"];
  packageIntegrityVerified: boolean;
  submissionPresent: boolean;
  placementCounts: { confirmed: number; completed: number };
  fulfillment: {
    present: boolean;
    kind: CampaignProductionCloseoutRawRow["fulfillment_kind"];
    occurredAt: string | null;
    occurredAtDisplay: string | null;
    actualQuantity: number | null;
    confirmationSource: string | null;
    evidenceReference: string | null;
    discrepancyNote: string | null;
    recordedByDisplayName: string | null;
  };
  completion: {
    present: boolean;
    completedAt: string | null;
    completedAtDisplay: string | null;
    completedByDisplayName: string | null;
  };
};

export class CampaignProductionCloseoutValidationError extends Error {
  constructor() { super("CAMPAIGN_PRODUCTION_CLOSEOUT_INVALID"); this.name = "CampaignProductionCloseoutValidationError"; }
}

function invalid(): never { throw new CampaignProductionCloseoutValidationError(); }
function exactRecord(value: unknown): Record<string, unknown> {
  if (typeof value !== "object" || value === null || Array.isArray(value)
    || Object.getPrototypeOf(value) !== Object.prototype
    || Reflect.ownKeys(value).some((key) => typeof key !== "string")) invalid();
  const descriptors = Object.getOwnPropertyDescriptors(value);
  if (Object.keys(descriptors).length !== ROW_KEYS.length
    || ROW_KEYS.some((key) => !descriptors[key]?.enumerable || !("value" in descriptors[key]))) invalid();
  return value as Record<string, unknown>;
}
function timestamp(value: unknown): string {
  if (typeof value !== "string" || !Number.isFinite(Date.parse(value))) invalid();
  return new Date(value).toISOString();
}
function safeText(value: unknown, max: number): string {
  if (typeof value !== "string" || value !== value.normalize("NFKC").trim()
    || [...value].length < 1 || [...value].length > max || /[<>\u0000-\u001f\u007f]/u.test(value)) invalid();
  return value;
}
function count(value: unknown, max = 10_000_000): number {
  if (!Number.isInteger(value) || (value as number) < 0 || (value as number) > max) invalid();
  return value as number;
}

export function validateCampaignProductionCloseoutResult(
  value: unknown,
  expectedCampaignId: string,
): CampaignProductionCloseoutRawRow {
  const row = exactRecord(value);
  if (!UUID.test(expectedCampaignId) || row.campaign_id !== expectedCampaignId
    || typeof row.campaign_status !== "string" || !STATUSES.has(row.campaign_status)
    || typeof row.package_integrity_verified !== "boolean"
    || typeof row.submission_present !== "boolean"
    || typeof row.fulfillment_present !== "boolean"
    || typeof row.completion_present !== "boolean") invalid();
  const confirmed = count(row.confirmed_placement_count, 500);
  const completed = count(row.completed_placement_count, 500);
  if (!row.submission_present) invalid();

  let fulfillment: Pick<CampaignProductionCloseoutRawRow, "fulfillment_kind" | "occurred_at" | "actual_quantity" | "confirmation_source" | "evidence_reference" | "discrepancy_note" | "recorded_by_display_name">;
  if (row.fulfillment_present) {
    if (typeof row.fulfillment_kind !== "string" || !KINDS.has(row.fulfillment_kind)) invalid();
    fulfillment = {
      fulfillment_kind: row.fulfillment_kind as "mailed" | "published",
      occurred_at: timestamp(row.occurred_at),
      actual_quantity: row.actual_quantity === null ? null : count(row.actual_quantity),
      confirmation_source: safeText(row.confirmation_source, 160),
      evidence_reference: safeText(row.evidence_reference, 500),
      discrepancy_note: row.discrepancy_note === null ? null : safeText(row.discrepancy_note, 2000),
      recorded_by_display_name: safeText(row.recorded_by_display_name, 160),
    };
  } else {
    if ([row.fulfillment_kind, row.occurred_at, row.actual_quantity, row.confirmation_source,
      row.evidence_reference, row.discrepancy_note, row.recorded_by_display_name].some((item) => item !== null)
      || row.campaign_status !== "sent_to_printer" || row.completion_present) invalid();
    fulfillment = { fulfillment_kind: null, occurred_at: null, actual_quantity: null,
      confirmation_source: null, evidence_reference: null, discrepancy_note: null,
      recorded_by_display_name: null };
  }

  let completedAt: string | null = null;
  let completedBy: string | null = null;
  if (row.completion_present) {
    completedAt = timestamp(row.completed_at);
    completedBy = safeText(row.completed_by_display_name, 160);
    if (!row.fulfillment_present || row.campaign_status !== "completed" || confirmed !== 0) invalid();
  } else if (row.completed_at !== null || row.completed_by_display_name !== null
    || row.campaign_status === "completed") invalid();

  return {
    campaign_id: expectedCampaignId,
    campaign_status: row.campaign_status as CampaignProductionCloseoutRawRow["campaign_status"],
    package_integrity_verified: row.package_integrity_verified,
    submission_present: true,
    fulfillment_present: row.fulfillment_present,
    ...fulfillment,
    completion_present: row.completion_present,
    completed_at: completedAt,
    completed_by_display_name: completedBy,
    confirmed_placement_count: confirmed,
    completed_placement_count: completed,
  };
}

function display(value: string | null): string | null {
  return value === null ? null : new Intl.DateTimeFormat("en-US", {
    dateStyle: "medium", timeStyle: "short", timeZone: "UTC",
  }).format(new Date(value)) + " UTC";
}

export function buildCampaignProductionCloseoutViewModel(
  row: CampaignProductionCloseoutRawRow,
): CampaignProductionCloseoutViewModel {
  return {
    campaignId: row.campaign_id,
    campaignStatus: row.campaign_status,
    packageIntegrityVerified: row.package_integrity_verified,
    submissionPresent: row.submission_present,
    placementCounts: { confirmed: row.confirmed_placement_count, completed: row.completed_placement_count },
    fulfillment: {
      present: row.fulfillment_present, kind: row.fulfillment_kind,
      occurredAt: row.occurred_at, occurredAtDisplay: display(row.occurred_at),
      actualQuantity: row.actual_quantity, confirmationSource: row.confirmation_source,
      evidenceReference: row.evidence_reference, discrepancyNote: row.discrepancy_note,
      recordedByDisplayName: row.recorded_by_display_name,
    },
    completion: {
      present: row.completion_present, completedAt: row.completed_at,
      completedAtDisplay: display(row.completed_at), completedByDisplayName: row.completed_by_display_name,
    },
  };
}

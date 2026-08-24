import "server-only";

import { getCurrentContext } from "@/lib/auth";
import {
  MANAGED_LEAD_CONTACT_CHANNELS,
  MANAGED_LEAD_CONTACT_OUTCOMES,
  MANAGED_LEAD_STAGES,
  type ManagedLeadContactChannel,
  type ManagedLeadContactOutcome,
  type ManagedLeadStage,
} from "@/lib/managed-leads";
import { hasExactOwnDataKeys, isCanonicalIsoTimestamp } from "@/lib/validation";

export type ManagedLeadDetailViewer = "provider" | "client";

export type ManagedLeadDetail = {
  leadKey: string;
  viewer: ManagedLeadDetailViewer;
  businessName: string;
  contactName: string;
  contactEmail: string | null;
  contactPhone: string | null;
  sourceLabel: string;
  contextNote: string | null;
  stage: ManagedLeadStage;
  assignedOperatorName: string;
  nextFollowUpOn: string | null;
  createdAt: string;
  updatedAt: string;
  organizationTimezone: string | null;
};

export type ManagedLeadAttempt = {
  attemptKey: string;
  channel: ManagedLeadContactChannel;
  outcome: ManagedLeadContactOutcome;
  summary: string | null;
  resultingStage: Exclude<ManagedLeadStage, "new" | "converted">;
  nextFollowUpOn: string | null;
  attemptedAt: string;
  recordedByName: string;
};

export type ManagedLeadDetailSnapshot = {
  lead: ManagedLeadDetail;
  attempts: ManagedLeadAttempt[];
  evaluatedAttemptCount: number;
  isTruncated: boolean;
  evaluationComplete: boolean;
};

type RpcClient = {
  rpc: (name: string, args: Record<string, unknown>) => PromiseLike<{
    data: unknown;
    error: unknown;
  }>;
};

const ROW_KEYS = [
  "lead_key", "viewer_kind", "business_name", "contact_name",
  "contact_email", "contact_phone", "source_label", "context_note",
  "lead_stage", "assigned_operator_name", "next_follow_up_on",
  "created_at", "updated_at", "organization_timezone", "attempt_key",
  "attempt_channel", "attempt_outcome", "attempt_summary",
  "resulting_stage", "attempt_next_follow_up_on", "attempted_at",
  "recorded_by_name", "evaluated_attempt_count", "is_truncated",
  "evaluation_complete",
] as const;
const ATTEMPT_KEYS = ROW_KEYS.slice(14, 22);
const OPAQUE_KEY = /^msp1_[0-9a-f]{64}$/u;
const DATE = /^(\d{4})-(\d{2})-(\d{2})$/u;
const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]+$/u;
const PHONE = /^\+?[0-9() .-]{7,40}$/u;
const UNSAFE_TEXT = /[<>\p{Cc}\p{Cf}]/u;
const UUID_TEXT = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/iu;
const INTERNAL_TEXT = /(?:msp1_|org1_|[0-9a-f]{64}|organization_id|membership_id|relationship_id|assignment_id|operation_id|sqlstate|storage\/|direct mail|task)/iu;
const STAGES = new Set<string>(MANAGED_LEAD_STAGES);
const CHANNELS = new Set<string>(MANAGED_LEAD_CONTACT_CHANNELS);
const OUTCOMES = new Set<string>(MANAGED_LEAD_CONTACT_OUTCOMES);

export class ManagedLeadDetailQueryError extends Error {
  constructor() {
    super("Managed lead detail could not be loaded.");
    this.name = "ManagedLeadDetailQueryError";
  }
}
function fail(): never {
  throw new ManagedLeadDetailQueryError();
}

function exact(value: unknown): value is Record<(typeof ROW_KEYS)[number], unknown> {
  if (!hasExactOwnDataKeys(value, ROW_KEYS)) return false;
  const descriptors = Object.getOwnPropertyDescriptors(value);
  return ROW_KEYS.every((key) => descriptors[key]?.enumerable === true
    && !("get" in descriptors[key] || "set" in descriptors[key]));
}

function safeText(value: unknown, maximum: number): value is string {
  return typeof value === "string"
    && value === value.normalize("NFKC").trim()
    && [...value].length >= 1
    && [...value].length <= maximum
    && !UNSAFE_TEXT.test(value)
    && !UUID_TEXT.test(value)
    && !INTERNAL_TEXT.test(value);
}

function nullableSafeText(value: unknown, maximum: number): value is string | null {
  return value === null || safeText(value, maximum);
}

function canonicalDate(value: unknown): value is string {
  if (typeof value !== "string") return false;
  const match = DATE.exec(value);
  if (!match) return false;
  const date = new Date(0);
  date.setUTCFullYear(Number(match[1]), Number(match[2]) - 1, Number(match[3]));
  date.setUTCHours(0, 0, 0, 0);
  return date.getUTCFullYear() === Number(match[1])
    && date.getUTCMonth() === Number(match[2]) - 1
    && date.getUTCDate() === Number(match[3]);
}

function nullableDate(value: unknown): value is string | null {
  return value === null || canonicalDate(value);
}

function validTimezone(value: unknown): value is string {
  if (typeof value !== "string" || value.length < 1 || value.length > 100) return false;
  try {
    new Intl.DateTimeFormat("en-US", { timeZone: value }).format(0);
    return true;
  } catch {
    return false;
  }
}

function count(value: unknown): value is number {
  return Number.isSafeInteger(value) && (value as number) >= 0;
}

function sameLead(left: ManagedLeadDetail, right: ManagedLeadDetail): boolean {
  return JSON.stringify(left) === JSON.stringify(right);
}

function parseLead(row: Record<(typeof ROW_KEYS)[number], unknown>): ManagedLeadDetail {
  if (typeof row.lead_key !== "string" || !OPAQUE_KEY.test(row.lead_key)
    || row.viewer_kind !== "provider" && row.viewer_kind !== "client"
    || !safeText(row.business_name, 160) || !safeText(row.contact_name, 160)
    || !(row.contact_email === null || typeof row.contact_email === "string"
      && row.contact_email === row.contact_email.toLowerCase()
      && row.contact_email.length <= 320 && EMAIL.test(row.contact_email)
      && !UUID_TEXT.test(row.contact_email) && !INTERNAL_TEXT.test(row.contact_email))
    || !(row.contact_phone === null || typeof row.contact_phone === "string"
      && PHONE.test(row.contact_phone) && !UUID_TEXT.test(row.contact_phone))
    || row.contact_email === null && row.contact_phone === null
    || !safeText(row.source_label, 80)
    || !nullableSafeText(row.context_note, 2_000)
    || typeof row.lead_stage !== "string" || !STAGES.has(row.lead_stage)
    || !safeText(row.assigned_operator_name, 160)
    || !nullableDate(row.next_follow_up_on)
    || !isCanonicalIsoTimestamp(row.created_at)
    || !isCanonicalIsoTimestamp(row.updated_at)
    || row.updated_at < row.created_at
    || !(row.organization_timezone === null || validTimezone(row.organization_timezone))) fail();

  const closed = row.lead_stage === "converted" || row.lead_stage === "closed_won"
    || row.lead_stage === "closed_lost";
  if (closed !== (row.next_follow_up_on === null)
    || row.viewer_kind === "client"
      && (row.context_note !== null || row.assigned_operator_name !== "304 team")) fail();

  return {
    leadKey: row.lead_key,
    viewer: row.viewer_kind,
    businessName: row.business_name,
    contactName: row.contact_name,
    contactEmail: row.contact_email,
    contactPhone: row.contact_phone,
    sourceLabel: row.source_label,
    contextNote: row.context_note,
    stage: row.lead_stage as ManagedLeadStage,
    assignedOperatorName: row.assigned_operator_name,
    nextFollowUpOn: row.next_follow_up_on,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
    organizationTimezone: row.organization_timezone as string | null,
  };
}

function parseAttempt(
  row: Record<(typeof ROW_KEYS)[number], unknown>,
  viewer: ManagedLeadDetailViewer,
): ManagedLeadAttempt {
  if (typeof row.attempt_key !== "string" || !OPAQUE_KEY.test(row.attempt_key)
    || typeof row.attempt_channel !== "string" || !CHANNELS.has(row.attempt_channel)
    || typeof row.attempt_outcome !== "string" || !OUTCOMES.has(row.attempt_outcome)
    || !nullableSafeText(row.attempt_summary, 2_000)
    || typeof row.resulting_stage !== "string"
    || row.resulting_stage === "new" || row.resulting_stage === "converted"
    || !STAGES.has(row.resulting_stage)
    || !nullableDate(row.attempt_next_follow_up_on)
    || !isCanonicalIsoTimestamp(row.attempted_at)
    || !safeText(row.recorded_by_name, 160)) fail();

  const closed = row.resulting_stage === "closed_won"
    || row.resulting_stage === "closed_lost";
  if (closed !== (row.attempt_next_follow_up_on === null)
    || viewer === "provider" && row.attempt_summary === null
    || viewer === "client"
      && (row.attempt_summary !== null || row.recorded_by_name !== "304 team")) fail();

  return {
    attemptKey: row.attempt_key,
    channel: row.attempt_channel as ManagedLeadContactChannel,
    outcome: row.attempt_outcome as ManagedLeadContactOutcome,
    summary: row.attempt_summary,
    resultingStage: row.resulting_stage as ManagedLeadAttempt["resultingStage"],
    nextFollowUpOn: row.attempt_next_follow_up_on,
    attemptedAt: row.attempted_at,
    recordedByName: row.recorded_by_name,
  };
}

export async function loadManagedLeadDetail(
  leadKey: string,
  attemptLimit = 50,
): Promise<ManagedLeadDetailSnapshot | null> {
  if (!OPAQUE_KEY.test(leadKey)
    || !Number.isSafeInteger(attemptLimit)
    || attemptLimit < 1
    || attemptLimit > 100) fail();
  const { supabase, organizationId } = await getCurrentContext().catch(fail);
  let result;
  try {
    result = await (supabase as unknown as RpcClient).rpc("get_managed_lead_detail", {
      p_org_id: organizationId,
      p_lead_key: leadKey,
      p_attempt_limit: attemptLimit,
    });
  } catch {
    return fail();
  }
  if (result.error || !Array.isArray(result.data) || result.data.length > attemptLimit) fail();
  if (result.data.length === 0) return null;

  let lead: ManagedLeadDetail | null = null;
  let evaluatedAttemptCount: number | null = null;
  let isTruncated: boolean | null = null;
  let evaluationComplete: boolean | null = null;
  const attempts: ManagedLeadAttempt[] = [];
  for (const value of result.data) {
    if (!exact(value)
      || !count(value.evaluated_attempt_count)
      || typeof value.is_truncated !== "boolean"
      || typeof value.evaluation_complete !== "boolean") fail();
    const parsedLead = parseLead(value);
    if (parsedLead.leadKey !== leadKey || lead && !sameLead(lead, parsedLead)) fail();
    lead = parsedLead;
    if (evaluatedAttemptCount !== null
      && (evaluatedAttemptCount !== value.evaluated_attempt_count
        || isTruncated !== value.is_truncated
        || evaluationComplete !== value.evaluation_complete)) fail();
    evaluatedAttemptCount = value.evaluated_attempt_count;
    isTruncated = value.is_truncated;
    evaluationComplete = value.evaluation_complete;

    if (value.attempt_key === null) {
      if (result.data.length !== 1 || value.evaluated_attempt_count !== 0
        || ATTEMPT_KEYS.some((key) => value[key] !== null)) fail();
      continue;
    }
    attempts.push(parseAttempt(value, parsedLead.viewer));
  }

  if (!lead || evaluatedAttemptCount === null || isTruncated === null
    || evaluationComplete === null
    || new Set(attempts.map((attempt) => attempt.attemptKey)).size !== attempts.length
    || attempts.some((attempt, index) => index > 0
      && attempts[index - 1].attemptedAt < attempt.attemptedAt)
    || evaluatedAttemptCount < attempts.length
    || isTruncated !== (evaluatedAttemptCount > attemptLimit)
    || evaluationComplete !== (lead.organizationTimezone !== null && !isTruncated)) fail();

  return { lead, attempts, evaluatedAttemptCount, isTruncated, evaluationComplete };
}

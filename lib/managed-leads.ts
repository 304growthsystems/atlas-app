import "server-only";

import { getCurrentContext } from "@/lib/auth";
import { hasExactOwnDataKeys } from "@/lib/validation";

export const MANAGED_LEAD_STAGES = [
  "new", "follow_up", "qualified", "converted", "closed_won", "closed_lost",
] as const;
export const MANAGED_LEAD_CONTACT_CHANNELS = [
  "email", "phone", "meeting", "other",
] as const;
export const MANAGED_LEAD_CONTACT_OUTCOMES = [
  "connected", "left_message", "no_answer", "email_sent", "meeting_held", "other",
] as const;

export type ManagedLeadStage = typeof MANAGED_LEAD_STAGES[number];
export type ManagedLeadContactChannel = typeof MANAGED_LEAD_CONTACT_CHANNELS[number];
export type ManagedLeadContactOutcome = typeof MANAGED_LEAD_CONTACT_OUTCOMES[number];

export type ManagedLeadAssignee = {
  assigneeKey: string;
  assigneeName: string;
  effectiveRole: "administrator" | "sales_manager" | "salesperson";
  isCurrentActor: boolean;
};

export type ManagedLead = {
  leadKey: string;
  businessName: string;
  contactName: string;
  contactEmail: string | null;
  contactPhone: string | null;
  sourceLabel: string;
  contextNote: string | null;
  stage: ManagedLeadStage;
  assignedOperatorName: string;
  nextFollowUpOn: string | null;
  version: number;
  contactAttemptCount: number;
  lastContactAttemptAt: string | null;
  urgency: "overdue" | "due_today" | "upcoming" | "closed";
};

export type ManagedLeadSnapshot = {
  leads: ManagedLead[];
  evaluatedLeadCount: number;
  isTruncated: boolean;
  evaluationComplete: boolean;
};

export type ManagedLeadCommandResult = {
  leadKey: string;
  stage: ManagedLeadStage;
  version: number;
  replayed: boolean;
};

export type CreateManagedLeadCommand = {
  assigneeKey: string;
  businessName: string;
  contactName: string;
  contactEmail: string | null;
  contactPhone: string | null;
  sourceLabel: string;
  contextNote: string | null;
  nextFollowUpOn: string;
  operationId: string;
};

export type RecordManagedLeadAttemptCommand = {
  leadKey: string;
  channel: ManagedLeadContactChannel;
  outcome: ManagedLeadContactOutcome;
  summary: string;
  resultingStage: Exclude<ManagedLeadStage, "new" | "converted">;
  nextFollowUpOn: string | null;
  operationId: string;
  expectedVersion: number;
};

export type ConvertManagedLeadCommand = {
  leadKey: string;
  operationId: string;
  expectedVersion: number;
  ownerKey: string;
  nextAction: string;
  nextActionDueAt: string;
  estimatedValueCents: string | null;
  currency: string | null;
  primaryServiceKey: string | null;
  additionalServiceKeys: string[];
};

export type ManagedLeadConversionResult = {
  leadKey: string;
  leadStage: "converted";
  leadVersion: number;
  opportunityKey: string;
  opportunityStage: "new";
  opportunityVersion: number;
  replayed: boolean;
};

export type ManagedLeadCommandFailure =
  | "MANAGED_LEAD_INVALID_INPUT"
  | "MANAGED_LEAD_OPERATION_CONFLICT"
  | "MANAGED_LEAD_STALE_VERSION"
  | "MANAGED_LEAD_INVALID_TRANSITION"
  | "NOT_AUTHORIZED"
  | "MANAGED_LEAD_COMMAND_FAILED";

type RpcClient = {
  rpc: (name: string, args?: Record<string, unknown>) => PromiseLike<{
    data: unknown;
    error: unknown;
  }>;
};

const OPAQUE_KEY = /^msp1_[0-9a-f]{64}$/;
const DATE = /^(\d{4})-(\d{2})-(\d{2})$/;
const TIMESTAMP = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?(?:Z|[+-]\d{2}:\d{2})$/;
const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const PHONE = /^\+?[0-9() .-]{7,40}$/;
const UUID_IN_TEXT = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/iu;
const UNSAFE_TEXT = /[<>\p{Cc}\p{Cf}]/u;
const INTERNAL_TEXT = /(?:msp1_[0-9a-f]{64}|organization_id|membership_id|relationship_id|assignment_id|operation_id|sqlstate|storage\/)/iu;
const ASSIGNEE_KEYS = [
  "assignee_key", "assignee_name", "effective_role", "is_current_actor",
] as const;
const LEAD_KEYS = [
  "lead_key", "business_name", "contact_name", "contact_email", "contact_phone",
  "source_label", "context_note", "lead_stage", "assigned_operator_name",
  "next_follow_up_on", "lead_version", "contact_attempt_count",
  "last_contact_attempt_at", "urgency_code", "evaluated_lead_count",
  "is_truncated", "evaluation_complete",
] as const;
const COMMAND_KEYS = ["lead_key", "lead_stage", "lead_version", "replayed"] as const;
const CONVERSION_KEYS = [
  "lead_key", "lead_stage", "lead_version", "opportunity_key",
  "opportunity_stage", "opportunity_version", "replayed",
] as const;
const ROLES = new Set(["administrator", "sales_manager", "salesperson"]);
const STAGES = new Set<string>(MANAGED_LEAD_STAGES);
const URGENCIES = new Set(["overdue", "due_today", "upcoming", "closed"]);

export class ManagedLeadQueryError extends Error {
  constructor() {
    super("Managed leads could not be loaded.");
    this.name = "ManagedLeadQueryError";
  }
}

function fail(): never {
  throw new ManagedLeadQueryError();
}

function exact(value: unknown, keys: readonly string[]): value is Record<string, unknown> {
  if (!hasExactOwnDataKeys(value, keys)) return false;
  const descriptors = Object.getOwnPropertyDescriptors(value);
  return keys.every((key) => descriptors[key]?.enumerable === true
    && !("get" in descriptors[key] || "set" in descriptors[key]));
}

function safeText(value: unknown, maximum: number): value is string {
  return typeof value === "string"
    && value === value.normalize("NFKC").trim()
    && [...value].length >= 1
    && [...value].length <= maximum
    && !UNSAFE_TEXT.test(value)
    && !UUID_IN_TEXT.test(value)
    && !INTERNAL_TEXT.test(value);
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

function integer(value: unknown): number {
  if (typeof value !== "number" || !Number.isSafeInteger(value) || value < 0) fail();
  return value;
}

function timestamp(value: unknown): value is string {
  return typeof value === "string" && TIMESTAMP.test(value)
    && Number.isFinite(Date.parse(value));
}

async function rows(name: string, args: Record<string, unknown>, maximum: number): Promise<unknown[]> {
  const { supabase } = await getCurrentContext();
  const result = await (supabase as unknown as RpcClient).rpc(name, args);
  if (result.error || !Array.isArray(result.data) || result.data.length > maximum) fail();
  return result.data;
}

export async function loadManagedLeadAssignees(): Promise<ManagedLeadAssignee[]> {
  const { organizationId } = await getCurrentContext();
  const result = await rows("get_managed_lead_assignees", { p_org_id: organizationId }, 200);
  const keys = new Set<string>();
  return result.map((value) => {
    if (!exact(value, ASSIGNEE_KEYS)
      || typeof value.assignee_key !== "string" || !OPAQUE_KEY.test(value.assignee_key)
      || !safeText(value.assignee_name, 160)
      || typeof value.effective_role !== "string" || !ROLES.has(value.effective_role)
      || typeof value.is_current_actor !== "boolean"
      || keys.has(value.assignee_key)) fail();
    keys.add(value.assignee_key);
    return {
      assigneeKey: value.assignee_key,
      assigneeName: value.assignee_name,
      effectiveRole: value.effective_role as ManagedLeadAssignee["effectiveRole"],
      isCurrentActor: value.is_current_actor,
    };
  });
}

export async function loadManagedLeads(limit = 100): Promise<ManagedLeadSnapshot> {
  if (!Number.isSafeInteger(limit) || limit < 1 || limit > 200) fail();
  const { organizationId } = await getCurrentContext();
  const result = await rows("get_managed_leads", {
    p_org_id: organizationId, p_limit: limit,
  }, limit);
  if (result.length === 0) fail();
  let evaluatedLeadCount: number | null = null;
  let isTruncated: boolean | null = null;
  let evaluationComplete: boolean | null = null;
  const leads = result.flatMap((value): ManagedLead[] => {
    if (!exact(value, LEAD_KEYS)
      || typeof value.evaluated_lead_count !== "number"
      || typeof value.is_truncated !== "boolean"
      || typeof value.evaluation_complete !== "boolean") fail();
    const currentCount = integer(value.evaluated_lead_count);
    if (evaluatedLeadCount !== null && (evaluatedLeadCount !== currentCount
      || isTruncated !== value.is_truncated
      || evaluationComplete !== value.evaluation_complete)) fail();
    evaluatedLeadCount = currentCount;
    isTruncated = value.is_truncated;
    evaluationComplete = value.evaluation_complete;
    if (value.lead_key === null) {
      if (result.length !== 1 || currentCount !== 0
        || value.is_truncated || LEAD_KEYS.slice(1, 14).some((key) => value[key] !== null)) fail();
      return [];
    }
    if (typeof value.lead_key !== "string" || !OPAQUE_KEY.test(value.lead_key)
      || !safeText(value.business_name, 160) || !safeText(value.contact_name, 160)
      || !(value.contact_email === null || (typeof value.contact_email === "string"
        && value.contact_email === value.contact_email.toLowerCase()
        && value.contact_email.length <= 320 && EMAIL.test(value.contact_email)))
      || !(value.contact_phone === null || (typeof value.contact_phone === "string"
        && PHONE.test(value.contact_phone)))
      || (value.contact_email === null && value.contact_phone === null)
      || !safeText(value.source_label, 80)
      || !(value.context_note === null || safeText(value.context_note, 2000))
      || typeof value.lead_stage !== "string" || !STAGES.has(value.lead_stage)
      || !safeText(value.assigned_operator_name, 160)
      || !(value.next_follow_up_on === null || canonicalDate(value.next_follow_up_on))
      || typeof value.lead_version !== "number" || integer(value.lead_version) < 1
      || typeof value.contact_attempt_count !== "number"
      || !(value.last_contact_attempt_at === null || timestamp(value.last_contact_attempt_at))
      || typeof value.urgency_code !== "string" || !URGENCIES.has(value.urgency_code)
      || ((value.lead_stage === "converted" || value.lead_stage === "closed_won"
        || value.lead_stage === "closed_lost")
        !== (value.next_follow_up_on === null && value.urgency_code === "closed"))) fail();
    return [{
      leadKey: value.lead_key,
      businessName: value.business_name,
      contactName: value.contact_name,
      contactEmail: value.contact_email,
      contactPhone: value.contact_phone,
      sourceLabel: value.source_label,
      contextNote: value.context_note,
      stage: value.lead_stage as ManagedLeadStage,
      assignedOperatorName: value.assigned_operator_name,
      nextFollowUpOn: value.next_follow_up_on,
      version: integer(value.lead_version),
      contactAttemptCount: integer(value.contact_attempt_count),
      lastContactAttemptAt: value.last_contact_attempt_at,
      urgency: value.urgency_code as ManagedLead["urgency"],
    }];
  });
  if (evaluatedLeadCount === null || isTruncated === null || evaluationComplete === null
    || new Set(leads.map((lead) => lead.leadKey)).size !== leads.length
    || evaluatedLeadCount < leads.length
    || isTruncated !== (evaluatedLeadCount > limit)
    || (isTruncated && evaluationComplete)) fail();
  return { leads, evaluatedLeadCount, isTruncated, evaluationComplete };
}

function commandResult(value: unknown, expectedVersion: number,
  expectedStages: readonly ManagedLeadStage[]): ManagedLeadCommandResult {
  if (!exact(value, COMMAND_KEYS)
    || typeof value.lead_key !== "string" || !OPAQUE_KEY.test(value.lead_key)
    || typeof value.lead_stage !== "string" || !expectedStages.includes(value.lead_stage as ManagedLeadStage)
    || value.lead_version !== expectedVersion
    || typeof value.replayed !== "boolean") fail();
  return {
    leadKey: value.lead_key,
    stage: value.lead_stage as ManagedLeadStage,
    version: value.lead_version,
    replayed: value.replayed,
  };
}

async function command(name: string, args: Record<string, unknown>, expectedVersion: number,
  expectedStages: readonly ManagedLeadStage[]): Promise<ManagedLeadCommandResult> {
  const result = await rows(name, args, 1);
  if (result.length !== 1) fail();
  return commandResult(result[0], expectedVersion, expectedStages);
}

export async function executeCreateManagedLead(
  input: CreateManagedLeadCommand,
): Promise<ManagedLeadCommandResult> {
  const { organizationId } = await getCurrentContext();
  return command("create_managed_lead", {
    p_org_id: organizationId,
    p_assignee_key: input.assigneeKey,
    p_business_name: input.businessName,
    p_contact_name: input.contactName,
    p_contact_email: input.contactEmail,
    p_contact_phone: input.contactPhone,
    p_source_label: input.sourceLabel,
    p_context_note: input.contextNote,
    p_next_follow_up_on: input.nextFollowUpOn,
    p_operation_id: input.operationId,
  }, 1, ["new"]);
}

export async function executeRecordManagedLeadAttempt(
  input: RecordManagedLeadAttemptCommand,
): Promise<ManagedLeadCommandResult> {
  const { organizationId } = await getCurrentContext();
  return command("record_managed_lead_contact_attempt", {
    p_org_id: organizationId,
    p_lead_key: input.leadKey,
    p_channel: input.channel,
    p_outcome: input.outcome,
    p_summary: input.summary,
    p_resulting_stage: input.resultingStage,
    p_next_follow_up_on: input.nextFollowUpOn,
    p_operation_id: input.operationId,
    p_expected_version: input.expectedVersion,
  }, input.expectedVersion + 1, [input.resultingStage]);
}

export async function executeConvertManagedLead(
  input: ConvertManagedLeadCommand,
): Promise<ManagedLeadConversionResult> {
  const { organizationId, supabase } = await getCurrentContext();
  const result = await (supabase as unknown as RpcClient).rpc(
    "convert_managed_lead_to_general_sales_opportunity",
    {
      p_org_id: organizationId,
      p_lead_key: input.leadKey,
      p_operation_id: input.operationId,
      p_expected_version: input.expectedVersion,
      p_owner_key: input.ownerKey,
      p_next_action: input.nextAction,
      p_next_action_due_at: input.nextActionDueAt,
      p_estimated_value_cents: input.estimatedValueCents,
      p_currency: input.currency,
      p_primary_service_key: input.primaryServiceKey,
      p_additional_service_keys: input.additionalServiceKeys,
    },
  );
  if (result.error) throw result.error;
  if (!Array.isArray(result.data) || result.data.length !== 1) fail();
  const value = result.data[0];
  if (!exact(value, CONVERSION_KEYS)
    || typeof value.lead_key !== "string" || !OPAQUE_KEY.test(value.lead_key)
    || value.lead_stage !== "converted"
    || value.lead_version !== input.expectedVersion + 1
    || typeof value.opportunity_key !== "string" || !OPAQUE_KEY.test(value.opportunity_key)
    || value.opportunity_stage !== "new"
    || value.opportunity_version !== 1
    || typeof value.replayed !== "boolean") fail();
  return {
    leadKey: value.lead_key,
    leadStage: value.lead_stage,
    leadVersion: value.lead_version,
    opportunityKey: value.opportunity_key,
    opportunityStage: value.opportunity_stage,
    opportunityVersion: value.opportunity_version,
    replayed: value.replayed,
  };
}

export function managedLeadCommandFailure(error: unknown): ManagedLeadCommandFailure {
  const message = typeof error === "object" && error !== null && "message" in error
    ? String(error.message) : "";
  for (const [token, publicFailure] of [
    ["MANAGED_LEAD_CONVERSION_INVALID_INPUT", "MANAGED_LEAD_INVALID_INPUT"],
    ["MANAGED_LEAD_CONVERSION_OPERATION_CONFLICT", "MANAGED_LEAD_OPERATION_CONFLICT"],
    ["MANAGED_LEAD_CONVERSION_STALE_VERSION", "MANAGED_LEAD_STALE_VERSION"],
    ["MANAGED_LEAD_CONVERSION_REQUIRES_QUALIFIED", "MANAGED_LEAD_INVALID_TRANSITION"],
  ] as const) {
    if (message.includes(token)) return publicFailure;
  }
  for (const token of [
    "MANAGED_LEAD_INVALID_INPUT", "MANAGED_LEAD_OPERATION_CONFLICT",
    "MANAGED_LEAD_STALE_VERSION", "MANAGED_LEAD_INVALID_TRANSITION",
    "NOT_AUTHORIZED",
  ] as const) {
    if (message.includes(token)) return token;
  }
  return "MANAGED_LEAD_COMMAND_FAILED";
}

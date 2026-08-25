import "server-only";

import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError } from "@/lib/query";
import {
  hasExactOwnDataKeys,
  isCanonicalCurrencyCode,
  isCanonicalIsoTimestamp,
  isCanonicalNonNegativeBigintString,
} from "@/lib/validation";

export const GENERAL_SALES_OPPORTUNITY_SOURCES = [
  "manual", "referral", "inbound", "outbound", "managed_lead", "website",
] as const;
export const GENERAL_SALES_OPPORTUNITY_STAGES = [
  "new", "qualified", "proposal", "decision", "won", "lost",
] as const;

export type GeneralSalesOpportunitySource =
  typeof GENERAL_SALES_OPPORTUNITY_SOURCES[number];
export type GeneralSalesOpportunityStage =
  typeof GENERAL_SALES_OPPORTUNITY_STAGES[number];

export type GeneralSalesOpportunityOwner = {
  ownerKey: string;
  ownerName: string;
  effectiveRole: "owner" | "administrator" | "sales_manager" | "salesperson";
  isCurrentActor: boolean;
};

export type GeneralSalesOpportunityClientOption = {
  clientKey: string;
  clientName: string;
};

export type GeneralSalesWonClientCandidate = GeneralSalesOpportunityClientOption & {
  isExactNameMatch: boolean;
};

export type GeneralSalesWonClientReview = {
  linkedClientKey: string | null;
  linkedClientName: string | null;
  candidates: GeneralSalesWonClientCandidate[];
  candidateCount: number;
  exactMatchCount: number;
  isTruncated: boolean;
  evaluationComplete: boolean;
};

export type GeneralSalesOpportunityServiceOption = {
  serviceKey: string;
  serviceName: string;
};

export type GeneralSalesOpportunity = {
  opportunityKey: string;
  title: string;
  partyName: string;
  stage: GeneralSalesOpportunityStage;
  ownerName: string;
  nextAction: string | null;
  nextActionDueAt: string | null;
  urgency: "overdue" | "due_today" | "upcoming" | "terminal";
  primaryServiceName: string | null;
  additionalServiceCount: number;
  estimatedValueCents: string | null;
  currency: string | null;
  canViewValue: boolean;
  version: number;
};

export type GeneralSalesOpportunitySnapshot = {
  opportunities: GeneralSalesOpportunity[];
  evaluatedOpportunityCount: number;
  isTruncated: boolean;
  evaluationComplete: boolean;
};

export type CreateGeneralSalesOpportunityCommand = {
  operationId: string;
  title: string;
  sourceType: GeneralSalesOpportunitySource;
  clientKey: string | null;
  prospectName: string | null;
  ownerKey: string;
  nextAction: string;
  nextActionDueAt: string;
  estimatedValueCents: string | null;
  currency: string | null;
  primaryServiceKey: string | null;
  additionalServiceKeys: string[];
};

export type UpdateGeneralSalesOpportunityCommand = {
  opportunityKey: string;
  operationId: string;
  expectedVersion: number;
  targetStage: GeneralSalesOpportunityStage;
  ownerKey: string;
  nextAction: string | null;
  nextActionDueAt: string | null;
};

export type UpdateGeneralSalesOpportunityDetailCommand = {
  opportunityKey: string;
  operationId: string;
  expectedVersion: number;
  ownerKey: string;
  nextAction: string;
  nextActionDueAt: string;
  primaryServiceKey: string | null;
  additionalServiceKeys: string[];
  estimatedValueCents: string | null;
  currency: string | null;
};

export type WinGeneralSalesOpportunityCommand = {
  opportunityKey: string;
  operationId: string;
  expectedVersion: number;
  resolution: "existing_client" | "new_client";
  clientKey: string | null;
  newClientName: string | null;
  createSeparateConfirmed: boolean;
};

export type GeneralSalesOpportunityHistoryItem = {
  eventType: "created" | "updated" | "won_client_linked";
  stage: GeneralSalesOpportunityStage;
  ownerName: string;
  nextAction: string | null;
  nextActionDueAt: string | null;
  serviceNames: string[];
  estimatedValueCents: string | null;
  currency: string | null;
  version: number;
  occurredAt: string;
};

export type GeneralSalesOpportunityDetail = {
  opportunityKey: string;
  title: string;
  partyKind: "client" | "prospect";
  partyName: string;
  stage: GeneralSalesOpportunityStage;
  ownerKey: string | null;
  ownerName: string;
  nextAction: string | null;
  nextActionDueAt: string | null;
  localDueOn: string | null;
  urgency: "overdue" | "due_today" | "upcoming" | "terminal";
  primaryServiceKey: string | null;
  primaryServiceName: string | null;
  additionalServiceKeys: string[];
  serviceNames: string[];
  estimatedValueCents: string | null;
  currency: string | null;
  canViewValue: boolean;
  version: number;
  sourceType: GeneralSalesOpportunitySource;
  sourceLeadKey: string | null;
  sourceLeadLabel: string | null;
  validTransitions: GeneralSalesOpportunityStage[];
  blockers: Array<"terminal" | "client_required_for_won" | "owner_unavailable" | "service_unavailable" | "timezone_unavailable">;
  history: GeneralSalesOpportunityHistoryItem[];
  historyCount: number;
  historyTruncated: boolean;
  evaluationComplete: boolean;
};

export type ClientSalesOpportunity = {
  opportunityKey: string;
  title: string;
  stage: GeneralSalesOpportunityStage;
  ownerName: string;
  nextAction: string | null;
  nextActionDueAt: string | null;
  localDueOn: string | null;
  urgency: "overdue" | "due_today" | "upcoming" | "terminal";
  primaryServiceName: string | null;
  estimatedValueCents: string | null;
  currency: string | null;
  canViewValue: boolean;
  version: number;
};

export type ClientSalesOpportunitySnapshot = {
  opportunities: ClientSalesOpportunity[];
  evaluatedOpportunityCount: number;
  isTruncated: boolean;
  evaluationComplete: boolean;
};

export type GeneralSalesOpportunityCreateCommand = CreateGeneralSalesOpportunityCommand;
export type GeneralSalesOpportunityUpdateCommand = UpdateGeneralSalesOpportunityCommand;

export type GeneralSalesOpportunityCommandResult = {
  opportunityKey: string;
  stage: GeneralSalesOpportunityStage;
  version: number;
  replayed: boolean;
};

export type GeneralSalesOpportunityCommandFailure =
  | "GENERAL_SALES_OPPORTUNITY_INVALID_INPUT"
  | "GENERAL_SALES_OPPORTUNITY_OPERATION_CONFLICT"
  | "GENERAL_SALES_OPPORTUNITY_STALE_VERSION"
  | "GENERAL_SALES_OPPORTUNITY_INVALID_TRANSITION"
  | "NOT_AUTHORIZED"
  | "GENERAL_SALES_OPPORTUNITY_COMMAND_FAILED";

type RpcClient = {
  rpc: (name: string, args: Record<string, unknown>) => PromiseLike<{
    data: unknown;
    error: unknown;
  }>;
};

const OPAQUE_KEY = /^msp1_[0-9a-f]{64}$/u;
const UNSAFE_TEXT = /[<>\p{Cc}\p{Cf}]/u;
const UUID_TEXT = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/iu;
const INTERNAL_TEXT = /(?:msp1_|org1_|[0-9a-f]{64}|organization_id|membership_id|relationship_id|assignment_id|operation_id|sqlstate|storage\/)/iu;
const SECRET_TEXT = /(?:password|passwd|api[ _-]?key|access[ _-]?token|secret|bearer)\s*[:=]|(?:^|\D)\d[\d -]{11,23}\d(?:\D|$)|(?:^|[^A-Za-z0-9])(?:sk|pk|rk)_[A-Za-z0-9_-]{16,}|eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}/iu;
const OWNER_ROLES = new Set(["owner", "administrator", "sales_manager", "salesperson"]);
const STAGES = new Set<string>(GENERAL_SALES_OPPORTUNITY_STAGES);
const URGENCIES = new Set(["overdue", "due_today", "upcoming", "terminal"]);
const OWNER_KEYS = ["owner_key", "owner_name", "effective_role", "is_current_actor"] as const;
const CLIENT_KEYS = ["client_key", "client_name"] as const;
const SERVICE_KEYS = ["service_key", "service_name"] as const;
const OPPORTUNITY_KEYS = [
  "opportunity_key", "title", "party_name", "opportunity_stage", "owner_name",
  "next_action", "next_action_due_at", "urgency_code", "primary_service_name",
  "additional_service_count", "estimated_value_cents", "currency", "can_view_value",
  "opportunity_version", "evaluated_opportunity_count", "is_truncated",
  "evaluation_complete",
] as const;
const OPPORTUNITY_ITEM_KEYS = OPPORTUNITY_KEYS.slice(0, 14);
const COMMAND_KEYS = [
  "opportunity_key", "opportunity_stage", "opportunity_version", "replayed",
] as const;
const DETAIL_KEYS = [
  "opportunity_key", "title", "party_kind", "party_name", "stage",
  "owner_key", "owner_name", "next_action", "next_action_due_at",
  "local_due_on", "urgency_code", "primary_service_key",
  "primary_service_name", "additional_service_keys", "service_names",
  "estimated_value_cents", "currency", "can_view_value", "version",
  "source_type", "source_lead_key", "source_lead_label", "valid_transitions",
  "blockers", "event_type", "event_stage", "event_owner_key",
  "event_owner_name", "event_next_action", "event_next_action_due_at",
  "event_primary_service_key", "event_service_keys", "event_service_names",
  "event_estimated_value_cents", "event_currency", "event_version",
  "event_occurred_at", "history_count", "history_truncated",
  "evaluation_complete",
] as const;
const CLIENT_OPPORTUNITY_KEYS = [
  "opportunity_key", "title", "opportunity_stage", "owner_name",
  "next_action", "next_action_due_at", "local_due_on", "urgency_code",
  "primary_service_name", "estimated_value_cents", "currency", "can_view_value",
  "opportunity_version", "evaluated_opportunity_count", "is_truncated",
  "evaluation_complete",
] as const;
const WON_CLIENT_REVIEW_KEYS = [
  "client_key", "client_name", "is_exact_name_match", "linked_client_key",
  "linked_client_name", "candidate_count", "exact_match_count", "is_truncated",
  "evaluation_complete",
] as const;
const BLOCKERS = new Set([
  "terminal", "client_required_for_won", "owner_unavailable",
  "service_unavailable", "timezone_unavailable",
]);
const EVENT_TYPES = new Set(["created", "updated", "won_client_linked"]);

export class GeneralSalesOpportunityQueryError extends ApplicationQueryError {
  constructor() {
    super("General Sales opportunities");
    this.message = "General Sales opportunities could not be loaded.";
    this.name = "GeneralSalesOpportunityQueryError";
  }
}

function fail(): never {
  throw new GeneralSalesOpportunityQueryError();
}

function exact(value: unknown, keys: readonly string[]): value is Record<string, unknown> {
  if (!hasExactOwnDataKeys(value, keys)) return false;
  const descriptors = Object.getOwnPropertyDescriptors(value);
  return keys.every((key) => descriptors[key]?.enumerable === true);
}

function safeText(value: unknown, maximum: number): value is string {
  return typeof value === "string"
    && value === value.normalize("NFKC").trim()
    && [...value].length >= 1
    && [...value].length <= maximum
    && !UNSAFE_TEXT.test(value)
    && !UUID_TEXT.test(value)
    && !INTERNAL_TEXT.test(value)
    && !SECRET_TEXT.test(value);
}

function nonNegativeInteger(value: unknown): value is number {
  return typeof value === "number" && Number.isSafeInteger(value) && value >= 0;
}

function positiveInteger(value: unknown): value is number {
  return nonNegativeInteger(value) && value >= 1;
}

async function optionContext(): Promise<{
  organizationId: string;
  supabase: RpcClient;
}> {
  try {
    const { organizationId, supabase } = await getCurrentContext();
    return { organizationId, supabase: supabase as unknown as RpcClient };
  } catch {
    return fail();
  }
}

async function optionRows(
  name: string,
  keys: readonly string[],
): Promise<Array<Record<string, unknown>>> {
  const { organizationId, supabase } = await optionContext();
  let result;
  try {
    result = await supabase.rpc(name, { p_org_id: organizationId });
  } catch {
    return fail();
  }
  if (result.error || !Array.isArray(result.data) || result.data.length > 200
    || result.data.some((value) => !exact(value, keys))) fail();
  return result.data;
}

export async function loadGeneralSalesOpportunityOwners(): Promise<GeneralSalesOpportunityOwner[]> {
  const rows = await optionRows("get_general_sales_opportunity_owners", OWNER_KEYS);
  const seen = new Set<string>();
  return rows.map((row) => {
    if (typeof row.owner_key !== "string" || !OPAQUE_KEY.test(row.owner_key)
      || seen.has(row.owner_key) || !safeText(row.owner_name, 160)
      || typeof row.effective_role !== "string" || !OWNER_ROLES.has(row.effective_role)
      || typeof row.is_current_actor !== "boolean") fail();
    seen.add(row.owner_key);
    return {
      ownerKey: row.owner_key,
      ownerName: row.owner_name,
      effectiveRole: row.effective_role as GeneralSalesOpportunityOwner["effectiveRole"],
      isCurrentActor: row.is_current_actor,
    };
  });
}

export async function loadGeneralSalesOpportunityClients(): Promise<GeneralSalesOpportunityClientOption[]> {
  const rows = await optionRows("get_general_sales_opportunity_clients", CLIENT_KEYS);
  const seen = new Set<string>();
  return rows.map((row) => {
    if (typeof row.client_key !== "string" || !OPAQUE_KEY.test(row.client_key)
      || seen.has(row.client_key) || !safeText(row.client_name, 160)) fail();
    seen.add(row.client_key);
    return { clientKey: row.client_key, clientName: row.client_name };
  });
}

export async function loadGeneralSalesOpportunityServices(): Promise<GeneralSalesOpportunityServiceOption[]> {
  const rows = await optionRows("get_general_sales_opportunity_services", SERVICE_KEYS);
  const seen = new Set<string>();
  return rows.map((row) => {
    if (typeof row.service_key !== "string" || !OPAQUE_KEY.test(row.service_key)
      || seen.has(row.service_key) || !safeText(row.service_name, 160)) fail();
    seen.add(row.service_key);
    return { serviceKey: row.service_key, serviceName: row.service_name };
  });
}

function parseOpportunity(row: Record<string, unknown>): GeneralSalesOpportunity {
  if (typeof row.opportunity_key !== "string" || !OPAQUE_KEY.test(row.opportunity_key)
    || !safeText(row.title, 160) || !safeText(row.party_name, 160)
    || typeof row.opportunity_stage !== "string" || !STAGES.has(row.opportunity_stage)
    || !safeText(row.owner_name, 160)
    || !(row.next_action === null || safeText(row.next_action, 500))
    || !(row.next_action_due_at === null || isCanonicalIsoTimestamp(row.next_action_due_at))
    || typeof row.urgency_code !== "string" || !URGENCIES.has(row.urgency_code)
    || !(row.primary_service_name === null || safeText(row.primary_service_name, 160))
    || !nonNegativeInteger(row.additional_service_count)
    || !(row.estimated_value_cents === null
      || isCanonicalNonNegativeBigintString(row.estimated_value_cents))
    || !(row.currency === null || isCanonicalCurrencyCode(row.currency))
    || typeof row.can_view_value !== "boolean"
    || !positiveInteger(row.opportunity_version)) fail();

  const terminal = row.opportunity_stage === "won" || row.opportunity_stage === "lost";
  if (terminal !== (row.urgency_code === "terminal")
    || (terminal
      ? row.next_action !== null || row.next_action_due_at !== null
      : row.next_action === null || row.next_action_due_at === null)
    || (row.estimated_value_cents === null) !== (row.currency === null)
    || !row.can_view_value && (row.estimated_value_cents !== null || row.currency !== null)) fail();

  return {
    opportunityKey: row.opportunity_key,
    title: row.title,
    partyName: row.party_name,
    stage: row.opportunity_stage as GeneralSalesOpportunityStage,
    ownerName: row.owner_name,
    nextAction: row.next_action,
    nextActionDueAt: row.next_action_due_at,
    urgency: row.urgency_code as GeneralSalesOpportunity["urgency"],
    primaryServiceName: row.primary_service_name,
    additionalServiceCount: row.additional_service_count,
    estimatedValueCents: row.estimated_value_cents,
    currency: row.currency,
    canViewValue: row.can_view_value,
    version: row.opportunity_version,
  };
}

export async function loadGeneralSalesOpportunities(
  limit = 100,
): Promise<GeneralSalesOpportunitySnapshot> {
  if (!Number.isSafeInteger(limit) || limit < 1 || limit > 200) fail();
  let context;
  try {
    context = await getCurrentContext();
  } catch {
    return fail();
  }
  let result;
  try {
    result = await (context.supabase as unknown as RpcClient).rpc(
      "get_general_sales_opportunities",
      { p_org_id: context.organizationId, p_limit: limit },
    );
  } catch {
    return fail();
  }
  if (result.error || !Array.isArray(result.data)
    || result.data.length < 1 || result.data.length > limit) fail();

  let metadata: Omit<GeneralSalesOpportunitySnapshot, "opportunities"> | null = null;
  const opportunities: GeneralSalesOpportunity[] = [];
  for (const value of result.data) {
    if (!exact(value, OPPORTUNITY_KEYS)
      || !nonNegativeInteger(value.evaluated_opportunity_count)
      || typeof value.is_truncated !== "boolean"
      || typeof value.evaluation_complete !== "boolean") fail();
    const current = {
      evaluatedOpportunityCount: value.evaluated_opportunity_count,
      isTruncated: value.is_truncated,
      evaluationComplete: value.evaluation_complete,
    };
    if (metadata && (metadata.evaluatedOpportunityCount !== current.evaluatedOpportunityCount
      || metadata.isTruncated !== current.isTruncated
      || metadata.evaluationComplete !== current.evaluationComplete)) fail();
    metadata = current;

    if (value.opportunity_key === null) {
      if (result.data.length !== 1 || current.evaluatedOpportunityCount !== 0
        || current.isTruncated || OPPORTUNITY_ITEM_KEYS.some((key) => value[key] !== null)) fail();
      continue;
    }
    opportunities.push(parseOpportunity(value));
  }
  if (!metadata || new Set(opportunities.map((item) => item.opportunityKey)).size
    !== opportunities.length
    || metadata.evaluatedOpportunityCount < opportunities.length
    || metadata.isTruncated !== (metadata.evaluatedOpportunityCount > limit)
    || metadata.isTruncated && metadata.evaluationComplete) fail();
  return { opportunities, ...metadata };
}

function canonicalDate(value: unknown): value is string {
  if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}$/u.test(value)) return false;
  const date = new Date(`${value}T00:00:00.000Z`);
  return Number.isFinite(date.valueOf()) && date.toISOString().slice(0, 10) === value;
}

function safeStringArray(
  value: unknown,
  maximumItems: number,
  item: (candidate: unknown) => boolean,
): value is string[] {
  return Array.isArray(value) && value.length <= maximumItems
    && value.every(item) && new Set(value).size === value.length;
}

function nullableText(value: unknown, maximum: number): value is string | null {
  return value === null || safeText(value, maximum);
}

export async function loadGeneralSalesOpportunityDetail(
  opportunityKey: string,
): Promise<GeneralSalesOpportunityDetail> {
  if (!OPAQUE_KEY.test(opportunityKey)) fail();
  const { organizationId, supabase } = await getCurrentContext();
  const result = await (supabase as unknown as RpcClient).rpc(
    "get_general_sales_opportunity_detail",
    { p_org_id: organizationId, p_opportunity_key: opportunityKey },
  );
  if (result.error || !Array.isArray(result.data)
    || result.data.length < 1 || result.data.length > 100) fail();

  let detail: Omit<GeneralSalesOpportunityDetail, "history"> | null = null;
  const history: GeneralSalesOpportunityHistoryItem[] = [];
  for (const value of result.data) {
    if (!exact(value, DETAIL_KEYS)
      || value.opportunity_key !== opportunityKey
      || !safeText(value.title, 160)
      || !["client", "prospect"].includes(String(value.party_kind))
      || !safeText(value.party_name, 160)
      || typeof value.stage !== "string" || !STAGES.has(value.stage)
      || !(value.owner_key === null
        || typeof value.owner_key === "string" && OPAQUE_KEY.test(value.owner_key))
      || !safeText(value.owner_name, 160)
      || !nullableText(value.next_action, 500)
      || !(value.next_action_due_at === null || isCanonicalIsoTimestamp(value.next_action_due_at))
      || !(value.local_due_on === null || canonicalDate(value.local_due_on))
      || typeof value.urgency_code !== "string" || !URGENCIES.has(value.urgency_code)
      || !(value.primary_service_key === null
        || typeof value.primary_service_key === "string" && OPAQUE_KEY.test(value.primary_service_key))
      || !nullableText(value.primary_service_name, 160)
      || !safeStringArray(value.additional_service_keys ?? [], 20,
        (candidate) => typeof candidate === "string" && OPAQUE_KEY.test(candidate))
      || !safeStringArray(value.service_names ?? [], 21,
        (candidate) => safeText(candidate, 160))
      || !(value.estimated_value_cents === null
        || isCanonicalNonNegativeBigintString(value.estimated_value_cents))
      || !(value.currency === null || isCanonicalCurrencyCode(value.currency))
      || typeof value.can_view_value !== "boolean"
      || !positiveInteger(value.version)
      || typeof value.source_type !== "string"
      || !GENERAL_SALES_OPPORTUNITY_SOURCES.includes(value.source_type as GeneralSalesOpportunitySource)
      || !(value.source_lead_key === null
        || typeof value.source_lead_key === "string" && OPAQUE_KEY.test(value.source_lead_key))
      || !nullableText(value.source_lead_label, 160)
      || !safeStringArray(value.valid_transitions, 2,
        (candidate) => typeof candidate === "string" && STAGES.has(candidate))
      || !safeStringArray(value.blockers, 5,
        (candidate) => typeof candidate === "string" && BLOCKERS.has(candidate))
      || !nonNegativeInteger(value.history_count)
      || typeof value.history_truncated !== "boolean"
      || typeof value.evaluation_complete !== "boolean") fail();

    const terminal = value.stage === "won" || value.stage === "lost";
    if (terminal !== (value.urgency_code === "terminal")
      || terminal !== (value.next_action === null && value.next_action_due_at === null)
      || (value.primary_service_key === null) !== (value.primary_service_name === null)
      || (value.estimated_value_cents === null) !== (value.currency === null)
      || !value.can_view_value && (value.estimated_value_cents !== null || value.currency !== null)
      || (value.source_lead_key === null) !== (value.source_lead_label === null)
      || value.history_truncated !== (value.history_count > 100)
      || value.history_count < result.data.length) fail();

    const current = {
      opportunityKey,
      title: value.title as string,
      partyKind: value.party_kind as GeneralSalesOpportunityDetail["partyKind"],
      partyName: value.party_name as string,
      stage: value.stage as GeneralSalesOpportunityStage,
      ownerKey: value.owner_key as string | null,
      ownerName: value.owner_name as string,
      nextAction: value.next_action as string | null,
      nextActionDueAt: value.next_action_due_at as string | null,
      localDueOn: value.local_due_on as string | null,
      urgency: value.urgency_code as GeneralSalesOpportunityDetail["urgency"],
      primaryServiceKey: value.primary_service_key as string | null,
      primaryServiceName: value.primary_service_name as string | null,
      additionalServiceKeys: (value.additional_service_keys ?? []) as string[],
      serviceNames: (value.service_names ?? []) as string[],
      estimatedValueCents: value.estimated_value_cents as string | null,
      currency: value.currency as string | null,
      canViewValue: value.can_view_value,
      version: value.version,
      sourceType: value.source_type as GeneralSalesOpportunitySource,
      sourceLeadKey: value.source_lead_key as string | null,
      sourceLeadLabel: value.source_lead_label as string | null,
      validTransitions: value.valid_transitions as GeneralSalesOpportunityStage[],
      blockers: value.blockers as GeneralSalesOpportunityDetail["blockers"],
      historyCount: value.history_count,
      historyTruncated: value.history_truncated,
      evaluationComplete: value.evaluation_complete,
    };
    if (detail && JSON.stringify(detail) !== JSON.stringify(current)) fail();
    detail = current;

    if (value.event_type === null) continue;
    if (typeof value.event_type !== "string" || !EVENT_TYPES.has(value.event_type)
      || typeof value.event_stage !== "string" || !STAGES.has(value.event_stage)
      || !(value.event_owner_key === null
        || typeof value.event_owner_key === "string" && OPAQUE_KEY.test(value.event_owner_key))
      || !safeText(value.event_owner_name, 160)
      || !nullableText(value.event_next_action, 500)
      || !(value.event_next_action_due_at === null
        || isCanonicalIsoTimestamp(value.event_next_action_due_at))
      || !(value.event_primary_service_key === null
        || typeof value.event_primary_service_key === "string"
          && OPAQUE_KEY.test(value.event_primary_service_key))
      || !safeStringArray(value.event_service_keys ?? [], 21,
        (candidate) => typeof candidate === "string" && OPAQUE_KEY.test(candidate))
      || !safeStringArray(value.event_service_names ?? [], 21,
        (candidate) => safeText(candidate, 160))
      || !(value.event_estimated_value_cents === null
        || isCanonicalNonNegativeBigintString(value.event_estimated_value_cents))
      || !(value.event_currency === null || isCanonicalCurrencyCode(value.event_currency))
      || (value.event_estimated_value_cents === null) !== (value.event_currency === null)
      || !positiveInteger(value.event_version)
      || !isCanonicalIsoTimestamp(value.event_occurred_at)
      || !value.can_view_value && (value.event_estimated_value_cents !== null
        || value.event_currency !== null)) fail();
    history.push({
      eventType: value.event_type as GeneralSalesOpportunityHistoryItem["eventType"],
      stage: value.event_stage as GeneralSalesOpportunityStage,
      ownerName: value.event_owner_name as string,
      nextAction: value.event_next_action as string | null,
      nextActionDueAt: value.event_next_action_due_at as string | null,
      serviceNames: (value.event_service_names ?? []) as string[],
      estimatedValueCents: value.event_estimated_value_cents as string | null,
      currency: value.event_currency as string | null,
      version: value.event_version,
      occurredAt: value.event_occurred_at as string,
    });
  }
  if (!detail || history.length !== Math.min(detail.historyCount, 100)
    || new Set(history.map((item) => item.version)).size !== history.length) fail();
  return { ...detail, history };
}

export async function loadGeneralSalesWonClientReview(
  opportunityKey: string,
): Promise<GeneralSalesWonClientReview> {
  if (!OPAQUE_KEY.test(opportunityKey)) fail();
  const { organizationId, supabase } = await getCurrentContext();
  const result = await (supabase as unknown as RpcClient).rpc(
    "get_general_sales_won_client_review",
    { p_org_id: organizationId, p_opportunity_key: opportunityKey, p_limit: 200 },
  );
  if (result.error || !Array.isArray(result.data)
    || result.data.length < 1 || result.data.length > 200) fail();

  let summary: Omit<GeneralSalesWonClientReview, "candidates"> | null = null;
  const candidates: GeneralSalesWonClientCandidate[] = [];
  const seen = new Set<string>();
  for (const value of result.data) {
    if (!exact(value, WON_CLIENT_REVIEW_KEYS)
      || !(value.client_key === null
        || typeof value.client_key === "string" && OPAQUE_KEY.test(value.client_key))
      || !(value.client_name === null || safeText(value.client_name, 160))
      || !(value.is_exact_name_match === null
        || typeof value.is_exact_name_match === "boolean")
      || !(value.linked_client_key === null
        || typeof value.linked_client_key === "string"
          && OPAQUE_KEY.test(value.linked_client_key))
      || !(value.linked_client_name === null || safeText(value.linked_client_name, 160))
      || !nonNegativeInteger(value.candidate_count)
      || !nonNegativeInteger(value.exact_match_count)
      || typeof value.is_truncated !== "boolean"
      || typeof value.evaluation_complete !== "boolean"
      || (value.client_key === null) !== (value.client_name === null)
      || (value.client_key === null) !== (value.is_exact_name_match === null)
      || (value.linked_client_key === null) !== (value.linked_client_name === null)) fail();
    const current = {
      linkedClientKey: value.linked_client_key as string | null,
      linkedClientName: value.linked_client_name as string | null,
      candidateCount: value.candidate_count,
      exactMatchCount: value.exact_match_count,
      isTruncated: value.is_truncated,
      evaluationComplete: value.evaluation_complete,
    };
    if (summary && JSON.stringify(summary) !== JSON.stringify(current)) fail();
    summary = current;
    if (value.client_key !== null) {
      if (seen.has(value.client_key as string)) fail();
      seen.add(value.client_key as string);
      candidates.push({
        clientKey: value.client_key as string,
        clientName: value.client_name as string,
        isExactNameMatch: value.is_exact_name_match as boolean,
      });
    }
  }
  if (!summary || summary.candidateCount < candidates.length
    || summary.exactMatchCount !== candidates.filter((item) => item.isExactNameMatch).length
    || summary.isTruncated !== (summary.candidateCount > candidates.length)
    || summary.evaluationComplete !== !summary.isTruncated) fail();
  return { ...summary, candidates };
}

export async function loadGeneralSalesClientOpportunities(
  clientId: string,
  limit = 100,
): Promise<ClientSalesOpportunitySnapshot> {
  if (!Number.isSafeInteger(limit) || limit < 1 || limit > 200) fail();
  const { organizationId, supabase } = await getCurrentContext();
  const result = await (supabase as unknown as RpcClient).rpc(
    "get_general_sales_client_opportunities",
    { p_org_id: organizationId, p_client_id: clientId, p_limit: limit },
  );
  if (result.error || !Array.isArray(result.data)
    || result.data.length < 1 || result.data.length > limit) fail();
  let metadata: Omit<ClientSalesOpportunitySnapshot, "opportunities"> | null = null;
  const opportunities: ClientSalesOpportunity[] = [];
  for (const value of result.data) {
    if (!exact(value, CLIENT_OPPORTUNITY_KEYS)
      || !nonNegativeInteger(value.evaluated_opportunity_count)
      || typeof value.is_truncated !== "boolean"
      || typeof value.evaluation_complete !== "boolean"
      || typeof value.can_view_value !== "boolean") fail();
    const current = {
      evaluatedOpportunityCount: value.evaluated_opportunity_count,
      isTruncated: value.is_truncated,
      evaluationComplete: value.evaluation_complete,
    };
    if (current.isTruncated && current.evaluationComplete
      || metadata && JSON.stringify(metadata) !== JSON.stringify(current)) fail();
    metadata = current;
    if (value.opportunity_key === null) {
      if (result.data.length !== 1 || value.evaluated_opportunity_count !== 0) fail();
      continue;
    }
    if (typeof value.opportunity_key !== "string" || !OPAQUE_KEY.test(value.opportunity_key)
      || !safeText(value.title, 160)
      || typeof value.opportunity_stage !== "string" || !STAGES.has(value.opportunity_stage)
      || !safeText(value.owner_name, 160)
      || !nullableText(value.next_action, 500)
      || !(value.next_action_due_at === null || isCanonicalIsoTimestamp(value.next_action_due_at))
      || !(value.local_due_on === null || canonicalDate(value.local_due_on))
      || typeof value.urgency_code !== "string" || !URGENCIES.has(value.urgency_code)
      || !nullableText(value.primary_service_name, 160)
      || !(value.estimated_value_cents === null
        || isCanonicalNonNegativeBigintString(value.estimated_value_cents))
      || !(value.currency === null || isCanonicalCurrencyCode(value.currency))
      || !positiveInteger(value.opportunity_version)
      || !value.can_view_value && (value.estimated_value_cents !== null || value.currency !== null)) fail();
    opportunities.push({
      opportunityKey: value.opportunity_key,
      title: value.title,
      stage: value.opportunity_stage as GeneralSalesOpportunityStage,
      ownerName: value.owner_name,
      nextAction: value.next_action,
      nextActionDueAt: value.next_action_due_at,
      localDueOn: value.local_due_on,
      urgency: value.urgency_code as ClientSalesOpportunity["urgency"],
      primaryServiceName: value.primary_service_name,
      estimatedValueCents: value.estimated_value_cents,
      currency: value.currency,
      canViewValue: value.can_view_value,
      version: value.opportunity_version,
    });
  }
  if (!metadata || metadata.evaluatedOpportunityCount < opportunities.length
    || metadata.isTruncated !== (metadata.evaluatedOpportunityCount > limit)) fail();
  return { opportunities, ...metadata };
}

function parseCommandResult(
  value: unknown,
  expectedStage: GeneralSalesOpportunityStage,
  expectedVersion: number,
): GeneralSalesOpportunityCommandResult {
  if (!exact(value, COMMAND_KEYS)
    || typeof value.opportunity_key !== "string" || !OPAQUE_KEY.test(value.opportunity_key)
    || value.opportunity_stage !== expectedStage
    || value.opportunity_version !== expectedVersion
    || typeof value.replayed !== "boolean") fail();
  return {
    opportunityKey: value.opportunity_key,
    stage: value.opportunity_stage as GeneralSalesOpportunityStage,
    version: value.opportunity_version,
    replayed: value.replayed,
  };
}

async function executeCommand(
  name: string,
  args: Record<string, unknown>,
  expectedStage: GeneralSalesOpportunityStage,
  expectedVersion: number,
): Promise<GeneralSalesOpportunityCommandResult> {
  const { organizationId, supabase } = await getCurrentContext();
  const result = await (supabase as unknown as RpcClient).rpc(name, {
    p_org_id: organizationId,
    ...args,
  });
  if (result.error) throw result.error;
  if (!Array.isArray(result.data) || result.data.length !== 1) fail();
  return parseCommandResult(result.data[0], expectedStage, expectedVersion);
}

export async function executeCreateGeneralSalesOpportunity(
  input: CreateGeneralSalesOpportunityCommand,
): Promise<GeneralSalesOpportunityCommandResult> {
  return executeCommand("create_general_sales_opportunity", {
    p_operation_id: input.operationId,
    p_title: input.title,
    p_source_type: input.sourceType,
    p_client_key: input.clientKey,
    p_prospect_name: input.prospectName,
    p_owner_key: input.ownerKey,
    p_next_action: input.nextAction,
    p_next_action_due_at: input.nextActionDueAt,
    p_estimated_value_cents: input.estimatedValueCents,
    p_currency: input.currency,
    p_primary_service_key: input.primaryServiceKey,
    p_additional_service_keys: input.additionalServiceKeys,
  }, "new", 1);
}

export async function executeUpdateGeneralSalesOpportunity(
  input: UpdateGeneralSalesOpportunityCommand,
): Promise<GeneralSalesOpportunityCommandResult> {
  return executeCommand("update_general_sales_opportunity", {
    p_opportunity_key: input.opportunityKey,
    p_operation_id: input.operationId,
    p_expected_version: input.expectedVersion,
    p_target_stage: input.targetStage,
    p_owner_key: input.ownerKey,
    p_next_action: input.nextAction,
    p_next_action_due_at: input.nextActionDueAt,
  }, input.targetStage, input.expectedVersion + 1);
}

export async function executeUpdateGeneralSalesOpportunityDetail(
  input: UpdateGeneralSalesOpportunityDetailCommand,
): Promise<GeneralSalesOpportunityCommandResult> {
  const detail = await loadGeneralSalesOpportunityDetail(input.opportunityKey);
  return executeCommand("update_general_sales_opportunity_detail", {
    p_opportunity_key: input.opportunityKey,
    p_operation_id: input.operationId,
    p_expected_version: input.expectedVersion,
    p_owner_key: input.ownerKey,
    p_next_action: input.nextAction,
    p_next_action_due_at: input.nextActionDueAt,
    p_primary_service_key: input.primaryServiceKey,
    p_additional_service_keys: input.additionalServiceKeys,
    p_estimated_value_cents: input.estimatedValueCents,
    p_currency: input.currency,
  }, detail.stage, input.expectedVersion + 1);
}

export async function executeWinGeneralSalesOpportunity(
  input: WinGeneralSalesOpportunityCommand,
): Promise<GeneralSalesOpportunityCommandResult> {
  return executeCommand("win_general_sales_opportunity", {
    p_opportunity_key: input.opportunityKey,
    p_operation_id: input.operationId,
    p_expected_version: input.expectedVersion,
    p_resolution: input.resolution,
    p_client_key: input.clientKey,
    p_new_client_name: input.newClientName,
    p_create_separate_confirmed: input.createSeparateConfirmed,
  }, "won", input.expectedVersion + 1);
}

export function generalSalesOpportunityCommandFailure(
  error: unknown,
): GeneralSalesOpportunityCommandFailure {
  const message = typeof error === "object" && error !== null && "message" in error
    ? String(error.message) : "";
  const mappings = [
    ["GENERAL_SALES_OPPORTUNITY_INVALID_INPUT", "GENERAL_SALES_OPPORTUNITY_INVALID_INPUT"],
    ["GENERAL_SALES_INVALID_INPUT", "GENERAL_SALES_OPPORTUNITY_INVALID_INPUT"],
    ["GENERAL_SALES_OPPORTUNITY_OPERATION_CONFLICT", "GENERAL_SALES_OPPORTUNITY_OPERATION_CONFLICT"],
    ["GENERAL_SALES_OPERATION_CONFLICT", "GENERAL_SALES_OPPORTUNITY_OPERATION_CONFLICT"],
    ["GENERAL_SALES_OPPORTUNITY_STALE_VERSION", "GENERAL_SALES_OPPORTUNITY_STALE_VERSION"],
    ["GENERAL_SALES_STALE_VERSION", "GENERAL_SALES_OPPORTUNITY_STALE_VERSION"],
    ["GENERAL_SALES_OPPORTUNITY_INVALID_TRANSITION", "GENERAL_SALES_OPPORTUNITY_INVALID_TRANSITION"],
    ["GENERAL_SALES_INVALID_TRANSITION", "GENERAL_SALES_OPPORTUNITY_INVALID_TRANSITION"],
    ["GENERAL_SALES_WON_LINKAGE_INVALID_INPUT", "GENERAL_SALES_OPPORTUNITY_INVALID_INPUT"],
    ["GENERAL_SALES_WON_LINKAGE_OPERATION_CONFLICT", "GENERAL_SALES_OPPORTUNITY_OPERATION_CONFLICT"],
    ["GENERAL_SALES_WON_LINKAGE_STALE_VERSION", "GENERAL_SALES_OPPORTUNITY_STALE_VERSION"],
    ["GENERAL_SALES_WON_LINKAGE_INVALID_TRANSITION", "GENERAL_SALES_OPPORTUNITY_INVALID_TRANSITION"],
    ["NOT_AUTHORIZED", "NOT_AUTHORIZED"],
  ] as const;
  for (const [privateToken, publicToken] of mappings) {
    if (message.includes(privateToken)) return publicToken;
  }
  return "GENERAL_SALES_OPPORTUNITY_COMMAND_FAILED";
}

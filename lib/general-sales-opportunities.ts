import "server-only";

import { getCurrentContext } from "@/lib/auth";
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

export class GeneralSalesOpportunityQueryError extends Error {
  constructor() {
    super("General Sales opportunities could not be loaded.");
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
    ["NOT_AUTHORIZED", "NOT_AUTHORIZED"],
  ] as const;
  for (const [privateToken, publicToken] of mappings) {
    if (message.includes(privateToken)) return publicToken;
  }
  return "GENERAL_SALES_OPPORTUNITY_COMMAND_FAILED";
}

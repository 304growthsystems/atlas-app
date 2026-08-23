import "server-only";

import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError } from "@/lib/query";
import {
  hasExactOwnDataKeys,
  isCanonicalIsoTimestamp,
  isCanonicalUuid,
} from "@/lib/validation";

export const CLIENT_REQUEST_KINDS = [
  "information", "asset", "document", "approval", "confirmation",
] as const;
export const CLIENT_REQUEST_STATES = [
  "requested", "received", "resolved", "canceled",
] as const;
export const CLIENT_REQUEST_CHANNELS = [
  "email", "phone", "meeting", "other",
] as const;
export const CLIENT_REQUEST_SENSITIVITIES = ["standard", "restricted"] as const;
export const CLIENT_REQUEST_RESPONSE_OUTCOMES = [
  "approved", "changes_requested", "declined", "acknowledged",
  "provided", "incomplete", "not_available",
] as const;
export const CLIENT_REQUEST_QUEUES = [
  "waiting_on_client", "human_review_required",
] as const;
export const CLIENT_REQUEST_URGENCIES = ["urgent", "standard"] as const;

export type ClientRequestKind = typeof CLIENT_REQUEST_KINDS[number];
export type ClientRequestState = typeof CLIENT_REQUEST_STATES[number];
export type ClientRequestChannel = typeof CLIENT_REQUEST_CHANNELS[number];
export type ClientRequestSensitivity = typeof CLIENT_REQUEST_SENSITIVITIES[number];
export type ClientRequestResponseOutcome =
  typeof CLIENT_REQUEST_RESPONSE_OUTCOMES[number];
export type ClientRequestQueue = typeof CLIENT_REQUEST_QUEUES[number];
export type ClientRequestUrgency = typeof CLIENT_REQUEST_URGENCIES[number];

export type ClientRequest360Item = {
  requestKey: string;
  state: ClientRequestState;
  kind: ClientRequestKind;
  title: string;
  instructions: string | null;
  responseOutcome: ClientRequestResponseOutcome | null;
  responseNote: string | null;
  sensitivity: ClientRequestSensitivity;
  channel: ClientRequestChannel;
  dueOn: string | null;
  requestedAt: string;
  updatedAt: string;
  detailRedacted: boolean;
  evaluatedRequestCount: number;
  isTruncated: boolean;
  evaluationComplete: boolean;
};

export type ClientRequestWorkspaceModel = {
  requestKey: string;
  requestState: ClientRequestState;
  requestKind: ClientRequestKind;
  title: string;
  instructions: string | null;
  responseOutcome: ClientRequestResponseOutcome | null;
  responseNote: string | null;
  sensitivity: ClientRequestSensitivity;
  channel: ClientRequestChannel;
  dueOn: string | null;
  requestedAt: string;
  updatedAt: string;
  requestVersion: number;
  detailRedacted: boolean;
  canRecordResponse: boolean;
  canResolve: boolean;
  canCancel: boolean;
};

export type ClientRequestAttentionItem = {
  itemKey: string;
  queue: ClientRequestQueue;
  urgency: ClientRequestUrgency;
  clientName: string;
  title: string;
  reason: string;
  dueOn: string | null;
  detailRedacted: boolean;
  evaluatedRequestCount: number;
  isTruncated: boolean;
  evaluationComplete: boolean;
};

type ClientRequestAttentionEvaluation = {
  evaluatedRequestCount: number;
  isTruncated: boolean;
  evaluationComplete: boolean;
};

const attentionEvaluations = new WeakMap<
  ClientRequestAttentionItem[], ClientRequestAttentionEvaluation
>();

export type ManagedClientRequestPortfolioItem = ClientRequestAttentionItem & {
  managedClientName: string;
  evaluatedRelationshipCount: number;
};

type ManagedClientRequestPortfolioEvaluation = ClientRequestAttentionEvaluation & {
  evaluatedRelationshipCount: number;
};

const portfolioEvaluations = new WeakMap<
  ManagedClientRequestPortfolioItem[], ManagedClientRequestPortfolioEvaluation
>();

export type ClientRequestCommandResult = {
  requestKey: string;
  state: ClientRequestState;
  version: number;
  replayed: boolean;
};

export type ClientRequestCommandFailure =
  | "NOT_AUTHORIZED"
  | "CLIENT_REQUEST_INVALID_INPUT"
  | "CLIENT_REQUEST_OPERATION_CONFLICT"
  | "CLIENT_REQUEST_SOURCE_CONFLICT"
  | "CLIENT_REQUEST_STALE_VERSION"
  | "CLIENT_REQUEST_INVALID_TRANSITION"
  | "CLIENT_REQUEST_COMMAND_FAILED";

export type CreateClientRequestCommand = {
  clientId: string;
  kind: ClientRequestKind;
  title: string;
  instructions: string;
  responsibleOwnerMembershipId: string;
  clientContactId: string | null;
  channel: ClientRequestChannel;
  dueOn: string | null;
  sensitivity: ClientRequestSensitivity;
  linkedTaskId: null;
  sourceSystem: string | null;
  sourceReference: string | null;
  operationId: string;
};

export type TransitionClientRequestCommand = {
  requestKey: string;
  action: "record_response" | "resolve_request" | "cancel_request";
  responseOutcome: ClientRequestResponseOutcome | null;
  responseNote: string | null;
  operationId: string;
  expectedVersion: number;
};

type RpcClient = {
  rpc: (name: string, args?: Record<string, unknown>) => PromiseLike<{
    data: unknown;
    error: unknown;
  }>;
};

const REQUEST_KEY = /^msp1_[0-9a-f]{64}$/;
const DATE = /^(\d{4})-(\d{2})-(\d{2})$/;
const UNSAFE_TEXT = /[<>\p{Cc}\p{Cf}]/u;
const UUID_IN_TEXT = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/iu;
const INTERNAL_TEXT = /(?:msp1_[0-9a-f]{64}|org1_[0-9a-f]{64}|[0-9a-f]{64}|sqlstate|organization_id|membership_id|relationship_id|assignment_id|operation_id|storage\/)/iu;
const KINDS = new Set<string>(CLIENT_REQUEST_KINDS);
const STATES = new Set<string>(CLIENT_REQUEST_STATES);
const CHANNELS = new Set<string>(CLIENT_REQUEST_CHANNELS);
const SENSITIVITIES = new Set<string>(CLIENT_REQUEST_SENSITIVITIES);
const OUTCOMES = new Set<string>(CLIENT_REQUEST_RESPONSE_OUTCOMES);
const QUEUES = new Set<string>(CLIENT_REQUEST_QUEUES);
const URGENCIES = new Set<string>(CLIENT_REQUEST_URGENCIES);

const REQUEST_360_KEYS = [
  "request_key", "request_state", "request_kind", "title", "instructions",
  "response_outcome", "response_note", "sensitivity", "channel", "due_on",
  "requested_at", "updated_at", "detail_redacted", "evaluated_request_count",
  "is_truncated", "evaluation_complete",
] as const;
const ATTENTION_KEYS = [
  "item_key", "queue_code", "urgency_code", "client_name", "title", "reason",
  "due_on", "detail_redacted", "evaluated_request_count", "is_truncated",
  "evaluation_complete",
] as const;
const FOCUS_KEYS = [
  "request_key", "request_state", "request_kind", "title", "instructions",
  "response_outcome", "response_note", "sensitivity", "channel", "due_on",
  "requested_at", "updated_at", "request_version", "detail_redacted",
  "can_record_response", "can_resolve", "can_cancel",
] as const;
const PORTFOLIO_KEYS = [
  "item_key", "queue_code", "urgency_code", "managed_client_name",
  "client_name", "title", "reason", "due_on", "detail_redacted",
  "evaluated_relationship_count", "evaluated_request_count", "is_truncated",
  "evaluation_complete",
] as const;
const COMMAND_KEYS = [
  "request_key", "request_state", "request_version", "replayed",
] as const;

function fail(label: string): never {
  throw new ApplicationQueryError(label);
}

function exactEnumerable(
  value: unknown,
  keys: readonly string[],
): value is Record<string, unknown> {
  if (!hasExactOwnDataKeys(value, keys)) return false;
  const descriptors = Object.getOwnPropertyDescriptors(value);
  return keys.every((key) => descriptors[key]?.enumerable === true
    && !("get" in descriptors[key] || "set" in descriptors[key]));
}

function known<T extends string>(value: unknown, values: Set<string>): value is T {
  return typeof value === "string" && values.has(value);
}

function canonicalText(value: unknown, maximum: number): value is string {
  return typeof value === "string"
    && value === value.normalize("NFKC").replace(/^ +| +$/gu, "")
    && [...value].length >= 1
    && [...value].length <= maximum
    && !UNSAFE_TEXT.test(value);
}

function safeDisplayText(value: unknown, maximum: number): value is string {
  return canonicalText(value, maximum)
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

function nullableDate(value: unknown): value is string | null {
  return value === null || canonicalDate(value);
}

function count(value: unknown, label: string): number {
  if (typeof value !== "number" || !Number.isSafeInteger(value) || value < 0) {
    return fail(label);
  }
  return value;
}

function validOutcomeForKind(
  kind: ClientRequestKind,
  outcome: ClientRequestResponseOutcome,
): boolean {
  return kind === "approval" || kind === "confirmation"
    ? ["approved", "changes_requested", "declined", "acknowledged"].includes(outcome)
    : ["provided", "incomplete", "not_available"].includes(outcome);
}

function parse360Row(value: unknown, limit: number): ClientRequest360Item {
  const label = "Client Requests";
  if (!exactEnumerable(value, REQUEST_360_KEYS)
    || typeof value.request_key !== "string" || !REQUEST_KEY.test(value.request_key)
    || !known<ClientRequestState>(value.request_state, STATES)
    || !known<ClientRequestKind>(value.request_kind, KINDS)
    || !known<ClientRequestSensitivity>(value.sensitivity, SENSITIVITIES)
    || !known<ClientRequestChannel>(value.channel, CHANNELS)
    || !(value.response_outcome === null
      || known<ClientRequestResponseOutcome>(value.response_outcome, OUTCOMES))
    || !nullableDate(value.due_on)
    || !isCanonicalIsoTimestamp(value.requested_at)
    || !isCanonicalIsoTimestamp(value.updated_at)
    || typeof value.detail_redacted !== "boolean"
    || typeof value.is_truncated !== "boolean"
    || typeof value.evaluation_complete !== "boolean") return fail(label);

  const evaluated = count(value.evaluated_request_count, label);
  const outcome = value.response_outcome as ClientRequestResponseOutcome | null;
  const state = value.request_state;
  const kind = value.request_kind;
  if (!safeDisplayText(value.title, 200)
    || !(value.instructions === null || safeDisplayText(value.instructions, 4_000))
    || !(value.response_note === null || safeDisplayText(value.response_note, 4_000))
    || value.updated_at < value.requested_at
    || value.is_truncated !== (evaluated > limit)
    || value.evaluation_complete !== true
    || (outcome !== null && !validOutcomeForKind(kind, outcome))
    || (state === "requested" && (outcome !== null || value.response_note !== null))
    || ((state === "received" || state === "resolved") && outcome === null)
    || (value.detail_redacted
      ? value.title !== "Restricted request"
        || value.instructions !== null || value.response_note !== null
      : value.instructions === null)) return fail(label);

  return {
    requestKey: value.request_key,
    state,
    kind,
    title: value.title,
    instructions: value.instructions as string | null,
    responseOutcome: outcome,
    responseNote: value.response_note as string | null,
    sensitivity: value.sensitivity,
    channel: value.channel,
    dueOn: value.due_on,
    requestedAt: value.requested_at,
    updatedAt: value.updated_at,
    detailRedacted: value.detail_redacted,
    evaluatedRequestCount: evaluated,
    isTruncated: value.is_truncated,
    evaluationComplete: true,
  };
}

function validAttentionSemantics(row: Record<string, unknown>): boolean {
  if (!known<ClientRequestQueue>(row.queue_code, QUEUES)
    || !known<ClientRequestUrgency>(row.urgency_code, URGENCIES)) return false;
  return row.queue_code === "waiting_on_client"
    ? row.reason === "Waiting on Client"
    : row.reason === "Client response requires human review"
      && row.urgency_code === "standard";
}

function parseAttentionBase(
  value: Record<string, unknown>,
  limit: number,
  label: string,
): ClientRequestAttentionItem {
  const evaluated = count(value.evaluated_request_count, label);
  if (typeof value.item_key !== "string" || !REQUEST_KEY.test(value.item_key)
    || !validAttentionSemantics(value)
    || !safeDisplayText(value.client_name, 240)
    || !safeDisplayText(value.title, 200)
    || !safeDisplayText(value.reason, 100)
    || !nullableDate(value.due_on)
    || typeof value.detail_redacted !== "boolean"
    || typeof value.is_truncated !== "boolean"
    || typeof value.evaluation_complete !== "boolean"
    || value.is_truncated !== (evaluated > limit)
    || (value.is_truncated && value.evaluation_complete)
    || (value.detail_redacted && value.title !== "Restricted request")) return fail(label);
  return {
    itemKey: value.item_key,
    queue: value.queue_code as ClientRequestQueue,
    urgency: value.urgency_code as ClientRequestUrgency,
    clientName: value.client_name,
    title: value.title,
    reason: value.reason,
    dueOn: value.due_on,
    detailRedacted: value.detail_redacted,
    evaluatedRequestCount: evaluated,
    isTruncated: value.is_truncated,
    evaluationComplete: value.evaluation_complete,
  };
}

function metadataEqual(
  left: ClientRequestAttentionItem,
  right: ClientRequestAttentionItem,
): boolean {
  return left.evaluatedRequestCount === right.evaluatedRequestCount
    && left.isTruncated === right.isTruncated
    && left.evaluationComplete === right.evaluationComplete;
}

async function readRows(
  context: Awaited<ReturnType<typeof getCurrentContext>>,
  rpcName: string,
  args: Record<string, unknown>,
  limit: number,
  label: string,
): Promise<unknown[]> {
  if (!isCanonicalUuid(context.organizationId)) return fail(label);
  try {
    const result = await (context.supabase as unknown as RpcClient).rpc(rpcName, args);
    if (result.error || !Array.isArray(result.data)
      || result.data.length > limit || result.data.length > 200) return fail(label);
    return result.data;
  } catch {
    return fail(label);
  }
}

function validLimit(limit: number, label: string): void {
  if (!Number.isSafeInteger(limit) || limit < 1 || limit > 200) fail(label);
}

export async function loadClientRequests360(
  clientId: string,
  limit = 100,
): Promise<ClientRequest360Item[]> {
  const label = "Client Requests";
  validLimit(limit, label);
  if (!isCanonicalUuid(clientId)) return fail(label);
  const context = await getCurrentContext().catch(() => fail(label));
  const { organizationId } = context;
  const rows = await readRows(context, "get_client_request_360", {
    p_org_id: organizationId,
    p_client_id: clientId,
    p_limit: limit,
  }, limit, label);
  const parsed = rows.map((row) => parse360Row(row, limit));
  if (new Set(parsed.map((row) => row.requestKey)).size !== parsed.length) fail(label);
  if (parsed.some((row) => row.evaluatedRequestCount < parsed.length
    || (parsed[0] && (row.evaluatedRequestCount !== parsed[0].evaluatedRequestCount
      || row.isTruncated !== parsed[0].isTruncated
      || row.evaluationComplete !== parsed[0].evaluationComplete)))) fail(label);
  return parsed;
}

function parseWorkspaceRow(
  value: unknown,
  expectedKey: string,
): ClientRequestWorkspaceModel {
  const label = "Client Request workspace";
  if (!exactEnumerable(value, FOCUS_KEYS)
    || value.request_key !== expectedKey
    || !known<ClientRequestState>(value.request_state, STATES)
    || !known<ClientRequestKind>(value.request_kind, KINDS)
    || !known<ClientRequestSensitivity>(value.sensitivity, SENSITIVITIES)
    || !known<ClientRequestChannel>(value.channel, CHANNELS)
    || !(value.response_outcome === null
      || known<ClientRequestResponseOutcome>(value.response_outcome, OUTCOMES))
    || !nullableDate(value.due_on)
    || !isCanonicalIsoTimestamp(value.requested_at)
    || !isCanonicalIsoTimestamp(value.updated_at)
    || typeof value.request_version !== "number"
    || !Number.isSafeInteger(value.request_version) || value.request_version < 1
    || typeof value.detail_redacted !== "boolean"
    || typeof value.can_record_response !== "boolean"
    || typeof value.can_resolve !== "boolean"
    || typeof value.can_cancel !== "boolean") return fail(label);

  const state = value.request_state;
  const kind = value.request_kind;
  const outcome = value.response_outcome as ClientRequestResponseOutcome | null;
  const redacted = value.detail_redacted;
  const requested = state === "requested";
  const received = state === "received";
  if (!safeDisplayText(value.title, 200)
    || !(value.instructions === null || safeDisplayText(value.instructions, 4_000))
    || !(value.response_note === null || safeDisplayText(value.response_note, 4_000))
    || value.updated_at < value.requested_at
    || (outcome !== null && !validOutcomeForKind(kind, outcome))
    || (requested && (outcome !== null || value.response_note !== null))
    || ((received || state === "resolved") && outcome === null)
    || (redacted
      ? value.title !== "Restricted request" || value.instructions !== null
        || outcome !== null || value.response_note !== null
      : value.instructions === null)
    || value.can_record_response !== (!redacted && requested)
    || (value.can_resolve && !received)
    || (value.can_cancel && !(requested || received))
    || (value.can_resolve !== value.can_cancel && received)
    || (state === "resolved" || state === "canceled")
      && (value.can_record_response || value.can_resolve || value.can_cancel)) {
    return fail(label);
  }

  return {
    requestKey: expectedKey,
    requestState: state,
    requestKind: kind,
    title: value.title,
    instructions: value.instructions as string | null,
    responseOutcome: outcome,
    responseNote: value.response_note as string | null,
    sensitivity: value.sensitivity,
    channel: value.channel,
    dueOn: value.due_on,
    requestedAt: value.requested_at,
    updatedAt: value.updated_at,
    requestVersion: value.request_version,
    detailRedacted: redacted,
    canRecordResponse: value.can_record_response,
    canResolve: value.can_resolve,
    canCancel: value.can_cancel,
  };
}

export async function loadClientRequestWorkspace(
  requestKey: string,
): Promise<ClientRequestWorkspaceModel | null> {
  const label = "Client Request workspace";
  if (!REQUEST_KEY.test(requestKey)) return fail(label);
  const context = await getCurrentContext().catch(() => fail(label));
  const rows = await readRows(context, "get_client_request_focus", {
    p_org_id: context.organizationId,
    p_request_key: requestKey,
  }, 1, label);
  return rows.length === 0 ? null : parseWorkspaceRow(rows[0], requestKey);
}

export async function loadClientRequestAttention(
  limit = 100,
): Promise<ClientRequestAttentionItem[]> {
  const label = "Client Request attention";
  validLimit(limit, label);
  const context = await getCurrentContext().catch(() => fail(label));
  const { organizationId } = context;
  const rows = await readRows(context, "get_client_request_attention", {
    p_org_id: organizationId,
    p_limit: limit,
  }, limit, label);
  let sentinel: ClientRequestAttentionEvaluation | null = null;
  const parsed = rows.flatMap((value) => {
    if (!exactEnumerable(value, ATTENTION_KEYS)) return fail(label);
    if (value.item_key === null) {
      if (rows.length !== 1 || ATTENTION_KEYS.slice(1, 8).some((key) => value[key] !== null)
        || value.evaluated_request_count !== 0
        || value.is_truncated !== false
        || typeof value.evaluation_complete !== "boolean") return fail(label);
      sentinel = {
        evaluatedRequestCount: 0,
        isTruncated: false,
        evaluationComplete: value.evaluation_complete,
      };
      return [];
    }
    return [parseAttentionBase(value, limit, label)];
  });
  if (new Set(parsed.map((row) => row.itemKey)).size !== parsed.length
    || parsed.some((row) => row.evaluatedRequestCount < parsed.length
      || (parsed[0] && !metadataEqual(row, parsed[0])))) return fail(label);
  attentionEvaluations.set(parsed, sentinel ?? {
    evaluatedRequestCount: parsed[0]?.evaluatedRequestCount ?? 0,
    isTruncated: parsed[0]?.isTruncated ?? false,
    evaluationComplete: parsed[0]?.evaluationComplete ?? false,
  });
  return parsed;
}

export function clientRequestAttentionEvaluation(
  rows: ClientRequestAttentionItem[],
): ClientRequestAttentionEvaluation {
  return attentionEvaluations.get(rows) ?? {
    evaluatedRequestCount: rows[0]?.evaluatedRequestCount ?? 0,
    isTruncated: rows[0]?.isTruncated ?? false,
    evaluationComplete: rows.length === 0 || Boolean(rows[0]?.evaluationComplete),
  };
}

export async function loadManagedClientRequestPortfolio(
  limit = 100,
): Promise<ManagedClientRequestPortfolioItem[]> {
  const label = "managed Client Request portfolio";
  validLimit(limit, label);
  const context = await getCurrentContext().catch(() => fail(label));
  const rows = await readRows(context, "get_managed_client_request_portfolio", {
    p_limit: limit,
  }, limit, label);
  let sentinel: ManagedClientRequestPortfolioEvaluation | null = null;
  const parsed = rows.flatMap((value): ManagedClientRequestPortfolioItem[] => {
    if (!exactEnumerable(value, PORTFOLIO_KEYS)) return fail(label);
    if (value.item_key === null) {
      if (rows.length !== 1 || PORTFOLIO_KEYS.slice(1, 9).some((key) => value[key] !== null)
        || value.evaluated_request_count !== 0
        || value.is_truncated !== false
        || typeof value.evaluation_complete !== "boolean") return fail(label);
      sentinel = {
        evaluatedRelationshipCount: count(value.evaluated_relationship_count, label),
        evaluatedRequestCount: 0,
        isTruncated: false,
        evaluationComplete: value.evaluation_complete,
      };
      return [];
    }
    if (!safeDisplayText(value.managed_client_name, 240)) return fail(label);
    const item = parseAttentionBase(value, limit, label);
    return [{
      ...item,
      managedClientName: value.managed_client_name,
      evaluatedRelationshipCount: count(value.evaluated_relationship_count, label),
    }];
  });
  const first = parsed[0];
  if (new Set(parsed.map((row) => row.itemKey)).size !== parsed.length
    || parsed.some((row) => row.evaluatedRequestCount < parsed.length
      || (first && (!metadataEqual(row, first)
        || row.evaluatedRelationshipCount !== first.evaluatedRelationshipCount)))) {
    return fail(label);
  }
  portfolioEvaluations.set(parsed, sentinel ?? {
    evaluatedRelationshipCount: parsed[0]?.evaluatedRelationshipCount ?? 0,
    evaluatedRequestCount: parsed[0]?.evaluatedRequestCount ?? 0,
    isTruncated: parsed[0]?.isTruncated ?? false,
    evaluationComplete: parsed[0]?.evaluationComplete ?? false,
  });
  return parsed;
}

export function managedClientRequestPortfolioEvaluation(
  rows: ManagedClientRequestPortfolioItem[],
): ManagedClientRequestPortfolioEvaluation {
  return portfolioEvaluations.get(rows) ?? {
    evaluatedRelationshipCount: rows[0]?.evaluatedRelationshipCount ?? 0,
    evaluatedRequestCount: rows[0]?.evaluatedRequestCount ?? 0,
    isTruncated: rows[0]?.isTruncated ?? false,
    evaluationComplete: rows.length === 0 || Boolean(rows[0]?.evaluationComplete),
  };
}

function commandResult(value: unknown, expectedState: ClientRequestState,
  expectedVersion: number): ClientRequestCommandResult {
  if (!exactEnumerable(value, COMMAND_KEYS)
    || typeof value.request_key !== "string" || !REQUEST_KEY.test(value.request_key)
    || !known<ClientRequestState>(value.request_state, STATES)
    || typeof value.request_version !== "number"
    || !Number.isSafeInteger(value.request_version) || value.request_version < 1
    || typeof value.replayed !== "boolean"
    || value.request_state !== expectedState
    || value.request_version !== expectedVersion) return fail("Client Request command");
  return {
    requestKey: value.request_key,
    state: value.request_state,
    version: value.request_version,
    replayed: value.replayed,
  };
}

async function executeCommand(
  name: "create_client_request" | "transition_client_request",
  args: Record<string, unknown>,
  expectedState: ClientRequestState,
  expectedVersion: number,
): Promise<ClientRequestCommandResult> {
  const { supabase, organizationId } = await getCurrentContext();
  const result = await (supabase as unknown as RpcClient).rpc(name, {
    p_org_id: organizationId,
    ...args,
  });
  if (result.error) throw result.error;
  if (!Array.isArray(result.data) || result.data.length !== 1) {
    return fail("Client Request command");
  }
  return commandResult(result.data[0], expectedState, expectedVersion);
}

export function executeCreateClientRequest(
  input: CreateClientRequestCommand,
): Promise<ClientRequestCommandResult> {
  return executeCommand("create_client_request", {
    p_client_id: input.clientId,
    p_kind: input.kind,
    p_title: input.title,
    p_instructions: input.instructions,
    p_responsible_owner_membership_id: input.responsibleOwnerMembershipId,
    p_client_contact_id: input.clientContactId,
    p_channel: input.channel,
    p_due_on: input.dueOn,
    p_sensitivity: input.sensitivity,
    p_linked_task_id: input.linkedTaskId,
    p_source_system: input.sourceSystem,
    p_source_reference: input.sourceReference,
    p_operation_id: input.operationId,
  }, "requested", 1);
}

export function executeTransitionClientRequest(
  input: TransitionClientRequestCommand,
): Promise<ClientRequestCommandResult> {
  return executeCommand("transition_client_request", {
    p_request_key: input.requestKey,
    p_action: input.action,
    p_response_outcome: input.responseOutcome,
    p_response_note: input.responseNote,
    p_operation_id: input.operationId,
    p_expected_version: input.expectedVersion,
  }, input.action === "record_response" ? "received"
    : input.action === "resolve_request" ? "resolved" : "canceled",
  input.expectedVersion + 1);
}

export function clientRequestCommandFailure(
  error: unknown,
): ClientRequestCommandFailure {
  const message = typeof error === "object" && error !== null && "message" in error
    ? String(error.message) : "";
  for (const token of [
    "CLIENT_REQUEST_OPERATION_CONFLICT",
    "CLIENT_REQUEST_SOURCE_CONFLICT",
    "CLIENT_REQUEST_STALE_VERSION",
    "CLIENT_REQUEST_INVALID_TRANSITION",
    "CLIENT_REQUEST_INVALID_INPUT",
    "NOT_AUTHORIZED",
  ] as const) {
    if (message.includes(token)) return token;
  }
  return "CLIENT_REQUEST_COMMAND_FAILED";
}

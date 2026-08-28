import "server-only";

import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError } from "@/lib/query";
import { hasExactOwnDataKeys, isCanonicalIsoTimestamp } from "@/lib/validation";

export const CLIENT_ACTION_NOTIFICATION_FAMILIES = [
  "client_request_awaiting_response",
  "client_response_received",
  "finalized_report_available",
] as const;
export const CLIENT_ACTION_NOTIFICATION_STATES = ["unread", "read"] as const;
export const CLIENT_ACTION_NOTIFICATION_ACTIONS = ["read", "dismiss"] as const;

export type ClientActionNotificationFamily =
  (typeof CLIENT_ACTION_NOTIFICATION_FAMILIES)[number];
export type ClientActionNotificationState =
  (typeof CLIENT_ACTION_NOTIFICATION_STATES)[number];
export type ClientActionNotificationAction =
  (typeof CLIENT_ACTION_NOTIFICATION_ACTIONS)[number];
export type ClientActionNotification = {
  notificationKey: string;
  family: ClientActionNotificationFamily;
  state: ClientActionNotificationState;
  version: number;
  title: string;
  detail: string;
  issuedAt: string;
};

export type ClientActionNotificationInbox = {
  items: ClientActionNotification[];
  evaluatedNotificationCount: number;
  isTruncated: boolean;
  evaluationComplete: boolean;
};

export type ClientActionNotificationCommandResult = {
  notificationKey: string;
  state: "read" | "dismissed";
  version: number;
  replayed: boolean;
};

export type ClientActionNotificationCommandFailure =
  | "CLIENT_ACTION_NOTIFICATION_INVALID_INPUT"
  | "CLIENT_ACTION_NOTIFICATION_OPERATION_CONFLICT"
  | "CLIENT_ACTION_NOTIFICATION_STALE_VERSION"
  | "CLIENT_ACTION_NOTIFICATION_INVALID_TRANSITION"
  | "NOT_AUTHORIZED"
  | "CLIENT_ACTION_NOTIFICATION_COMMAND_FAILED";

const KEY = /^msp1_[0-9a-f]{64}$/u;
const UNSAFE = /[<>\p{Cc}\p{Cf}]/u;
const INTERNAL = /(?:[0-9a-f]{8}-[0-9a-f-]{27,}|msp1_[0-9a-f]{64}|organization_id|membership_id|operation_id|storage\/)/iu;
const FAMILIES = new Set<string>(CLIENT_ACTION_NOTIFICATION_FAMILIES);
const STATES = new Set<string>(CLIENT_ACTION_NOTIFICATION_STATES);
const DESTINATIONS = new Set<string>(["client_request", "client_service_report"]);
const ROW_KEYS = [
  "notification_key", "family", "notification_state", "notification_version",
  "title", "detail", "issued_at", "destination_kind", "destination_key",
  "correlation_key", "evaluated_notification_count", "is_truncated",
  "evaluation_complete",
] as const;
const COMMAND_KEYS = [
  "notification_key", "notification_state", "notification_version", "replayed",
] as const;
const DESTINATION_KEYS = [
  "notification_key", "destination_kind", "destination_key",
] as const;

type Rpc = {
  rpc: (name: string, args: Record<string, unknown>) => PromiseLike<{
    data: unknown;
    error: unknown;
  }>;
};

function fail(label: string): never {
  throw new ApplicationQueryError(label);
}

function exact(value: unknown, keys: readonly string[]): value is Record<string, unknown> {
  if (!hasExactOwnDataKeys(value, keys)) return false;
  const descriptors = Object.getOwnPropertyDescriptors(value);
  return keys.every((key) => descriptors[key]?.enumerable === true
    && !("get" in descriptors[key] || "set" in descriptors[key]));
}

function safeText(value: unknown, expected?: string): value is string {
  return typeof value === "string"
    && value === value.normalize("NFKC").trim()
    && [...value].length >= 1
    && [...value].length <= 240
    && !UNSAFE.test(value)
    && !INTERNAL.test(value)
    && (expected === undefined || value === expected);
}

function safeInteger(value: unknown, minimum = 0): value is number {
  return typeof value === "number" && Number.isSafeInteger(value) && value >= minimum;
}

function familySemantics(row: Record<string, unknown>): boolean {
  if (row.family === "client_request_awaiting_response") {
    return row.title === "Client Request needs your response"
      && row.detail === "Open the existing Request to review and respond."
      && row.destination_kind === "client_request";
  }
  if (row.family === "client_response_received") {
    return row.title === "Client response received"
      && row.detail === "Open the existing Request to review and resolve the response."
      && row.destination_kind === "client_request";
  }
  return row.family === "finalized_report_available"
    && row.title === "Client Service Report is ready"
    && row.detail === "Open the finalized Report to review the latest delivery evidence."
    && row.destination_kind === "client_service_report";
}

function parseItem(
  row: Record<string, unknown>,
  limit: number,
): ClientActionNotification {
  if (typeof row.notification_key !== "string" || !KEY.test(row.notification_key)
    || typeof row.family !== "string" || !FAMILIES.has(row.family)
    || typeof row.notification_state !== "string" || !STATES.has(row.notification_state)
    || !safeInteger(row.notification_version, 1)
    || !safeText(row.title) || !safeText(row.detail)
    || !isCanonicalIsoTimestamp(row.issued_at)
    || typeof row.destination_kind !== "string"
    || !DESTINATIONS.has(row.destination_kind)
    || typeof row.destination_key !== "string" || !KEY.test(row.destination_key)
    || typeof row.correlation_key !== "string" || !KEY.test(row.correlation_key)
    || !safeInteger(row.evaluated_notification_count)
    || typeof row.is_truncated !== "boolean"
    || typeof row.evaluation_complete !== "boolean"
    || (row.notification_state === "unread"
      ? row.notification_version !== 1
      : (row.notification_version as number) < 2)
    || row.evaluated_notification_count < 1
    || row.is_truncated !== ((row.evaluated_notification_count as number) > limit)
    || row.evaluation_complete !== !row.is_truncated
    || !familySemantics(row)) {
    return fail("Client action notifications");
  }
  return {
    notificationKey: row.notification_key,
    family: row.family as ClientActionNotificationFamily,
    state: row.notification_state as ClientActionNotificationState,
    version: row.notification_version,
    title: row.title,
    detail: row.detail,
    issuedAt: row.issued_at,
  };
}

export async function loadClientActionNotifications(
  limit = 50,
): Promise<ClientActionNotificationInbox> {
  if (!Number.isSafeInteger(limit) || limit < 1 || limit > 100) {
    return fail("Client action notifications");
  }
  const context = await getCurrentContext().catch(() => fail("Client action notifications"));
  const result = await (context.supabase as unknown as Rpc).rpc(
    "get_client_action_notifications",
    { p_selected_org_id: context.organizationId, p_limit: limit },
  );
  if (result.error || !Array.isArray(result.data)
    || result.data.length < 1 || result.data.length > limit) {
    return fail("Client action notifications");
  }
  const rows = result.data;
  const items: ClientActionNotification[] = [];
  const correlationKeys: string[] = [];
  let evaluatedNotificationCount: number | null = null;
  let isTruncated: boolean | null = null;
  for (const value of rows) {
    if (!exact(value, ROW_KEYS)) return fail("Client action notifications");
    if (value.notification_key === null) {
      if (rows.length !== 1
        || ROW_KEYS.slice(1, 10).some((key) => value[key] !== null)
        || value.evaluated_notification_count !== 0
        || value.is_truncated !== false
        || value.evaluation_complete !== true) {
        return fail("Client action notifications");
      }
      evaluatedNotificationCount = 0;
      isTruncated = false;
      continue;
    }
    const item = parseItem(value, limit);
    correlationKeys.push(value.correlation_key as string);
    if (evaluatedNotificationCount === null) {
      evaluatedNotificationCount = value.evaluated_notification_count as number;
      isTruncated = value.is_truncated as boolean;
    } else if (value.evaluated_notification_count !== evaluatedNotificationCount
      || value.is_truncated !== isTruncated) {
      return fail("Client action notifications");
    }
    items.push(item);
  }
  if (evaluatedNotificationCount === null || isTruncated === null
    || new Set(items.map((item) => item.notificationKey)).size !== items.length
    || new Set(correlationKeys).size !== correlationKeys.length
    || evaluatedNotificationCount < items.length) {
    return fail("Client action notifications");
  }
  return {
    items,
    evaluatedNotificationCount,
    isTruncated,
    evaluationComplete: !isTruncated,
  };
}

function parseCommand(value: unknown): ClientActionNotificationCommandResult {
  if (!exact(value, COMMAND_KEYS)
    || typeof value.notification_key !== "string" || !KEY.test(value.notification_key)
    || !["read", "dismissed"].includes(String(value.notification_state))
    || !safeInteger(value.notification_version, 2)
    || typeof value.replayed !== "boolean") {
    return fail("Client action notification command");
  }
  return {
    notificationKey: value.notification_key,
    state: value.notification_state as "read" | "dismissed",
    version: value.notification_version,
    replayed: value.replayed,
  };
}

export async function executeClientActionNotificationTransition(input: {
  notificationKey: string;
  action: ClientActionNotificationAction;
  operationId: string;
  expectedVersion: number;
}): Promise<ClientActionNotificationCommandResult> {
  const context = await getCurrentContext();
  const result = await (context.supabase as unknown as Rpc).rpc(
    "transition_client_action_notification",
    {
      p_selected_org_id: context.organizationId,
      p_notification_key: input.notificationKey,
      p_action: input.action,
      p_operation_id: input.operationId,
      p_expected_version: input.expectedVersion,
    },
  );
  if (result.error) throw result.error;
  if (!Array.isArray(result.data) || result.data.length !== 1) {
    return fail("Client action notification command");
  }
  return parseCommand(result.data[0]);
}

export async function resolveClientActionNotificationDestination(
  notificationKey: string,
): Promise<string> {
  const context = await getCurrentContext();
  const result = await (context.supabase as unknown as Rpc).rpc(
    "enter_client_action_notification_destination",
    {
      p_selected_org_id: context.organizationId,
      p_notification_key: notificationKey,
    },
  );
  const row = Array.isArray(result.data) && result.data.length === 1
    ? result.data[0] : null;
  if (result.error || !exact(row, DESTINATION_KEYS)
    || row.notification_key !== notificationKey
    || typeof row.destination_kind !== "string"
    || !DESTINATIONS.has(row.destination_kind)
    || typeof row.destination_key !== "string" || !KEY.test(row.destination_key)) {
    return fail("Client action notification destination");
  }
  return row.destination_kind === "client_request"
    ? `/client-requests/${row.destination_key}`
    : `/client-service-reports?report=${row.destination_key}`;
}

export function clientActionNotificationCommandFailure(
  error: unknown,
): ClientActionNotificationCommandFailure {
  const message = typeof error === "object" && error !== null && "message" in error
    ? String(error.message) : "";
  for (const token of [
    "CLIENT_ACTION_NOTIFICATION_INVALID_INPUT",
    "CLIENT_ACTION_NOTIFICATION_OPERATION_CONFLICT",
    "CLIENT_ACTION_NOTIFICATION_STALE_VERSION",
    "CLIENT_ACTION_NOTIFICATION_INVALID_TRANSITION",
    "NOT_AUTHORIZED",
  ] as const) {
    if (message.includes(token)) return token;
  }
  return "CLIENT_ACTION_NOTIFICATION_COMMAND_FAILED";
}

import "server-only";

import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError, requireQueryArrayData } from "@/lib/query";
import {
  hasExactOwnDataKeys,
  isCanonicalIsoTimestamp,
  isCanonicalUuid,
} from "@/lib/validation";

export const CLIENT_ACTIVITY_WINDOWS = [30, 90] as const;
export const CLIENT_ACTIVITY_KINDS = [
  "client_created",
  "client_identity_updated",
  "client_owner_changed",
  "client_archived",
  "client_restored",
  "contact_created",
  "contact_updated",
  "contact_archived",
  "location_created",
  "location_updated",
  "location_archived",
  "client_service_assigned",
  "client_service_owner_changed",
  "client_service_activated",
  "client_service_paused",
  "client_service_resumed",
  "client_service_ended",
  "service_occurrence_materialized",
  "service_occurrence_completed",
  "service_occurrence_waived",
  "client_request_created",
  "client_request_response_received",
  "client_request_resolved",
  "client_request_canceled",
] as const;
export const CLIENT_ACTIVITY_ACTOR_CATEGORIES = [
  "client", "provider", "atlas",
] as const;

export type ClientActivityWindow = typeof CLIENT_ACTIVITY_WINDOWS[number];
export type ClientActivityKind = typeof CLIENT_ACTIVITY_KINDS[number];
export type ClientActivityActorCategory =
  typeof CLIENT_ACTIVITY_ACTOR_CATEGORIES[number];

export type ClientActivityItem = {
  activityKey: string;
  kind: ClientActivityKind;
  summary: string;
  contextLabel: string;
  actorCategory: ClientActivityActorCategory;
  occurredAt: string;
  destination: { kind: "client_request"; key: string } | null;
};

export type ClientActivityEvaluation = {
  organizationTimezone: string | null;
  windowDays: ClientActivityWindow;
  evaluatedActivityCount: number;
  isTruncated: boolean;
  evaluationComplete: boolean;
};

const ROW_KEYS = [
  "activity_key", "activity_kind", "summary_text", "context_label",
  "actor_category", "occurred_at", "destination_kind", "destination_key",
  "organization_timezone", "window_days", "evaluated_activity_count",
  "is_truncated", "evaluation_complete",
] as const;
const ACTIVITY_KEY = /^act1_[0-9a-f]{64}$/;
const REQUEST_KEY = /^msp1_[0-9a-f]{64}$/;
const UNSAFE_TEXT = /[<>\p{Cc}\p{Cf}]/u;
const UUID_IN_TEXT = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/iu;
const INTERNAL_TEXT = /(?:act1_|msp1_|org1_)[0-9a-f]{64}|\b[0-9a-f]{64}\b|sqlstate|organization_id|membership_id|relationship_id|assignment_id|operation_id|storage\//iu;
const KIND_SET = new Set<string>(CLIENT_ACTIVITY_KINDS);
const ACTOR_SET = new Set<string>(CLIENT_ACTIVITY_ACTOR_CATEGORIES);
const evaluations = new WeakMap<ClientActivityItem[], ClientActivityEvaluation>();

function fail(): never {
  throw new ApplicationQueryError("Client activity timeline");
}

function exactEnumerable(
  value: unknown,
): value is Record<(typeof ROW_KEYS)[number], unknown> {
  if (!hasExactOwnDataKeys(value, ROW_KEYS)) return false;
  const descriptors = Object.getOwnPropertyDescriptors(value);
  return ROW_KEYS.every((key) => descriptors[key]?.enumerable === true
    && !("get" in descriptors[key] || "set" in descriptors[key]));
}

function safeDisplayText(value: unknown, maximum: number): value is string {
  return typeof value === "string"
    && value === value.normalize("NFKC").replace(/^ +| +$/gu, "")
    && [...value].length >= 1
    && [...value].length <= maximum
    && !UNSAFE_TEXT.test(value)
    && !UUID_IN_TEXT.test(value)
    && !INTERNAL_TEXT.test(value);
}

function validTimezone(value: unknown): value is string {
  if (typeof value !== "string" || value.length < 1 || value.length > 100) {
    return false;
  }
  try {
    new Intl.DateTimeFormat("en-US", { timeZone: value }).format(0);
    return true;
  } catch {
    return false;
  }
}

function validMetadata(
  value: Record<(typeof ROW_KEYS)[number], unknown>,
  windowDays: ClientActivityWindow,
  limit: number,
): value is Record<(typeof ROW_KEYS)[number], unknown> & {
  organization_timezone: string;
  window_days: ClientActivityWindow;
  evaluated_activity_count: number;
  is_truncated: boolean;
  evaluation_complete: boolean;
} {
  return validTimezone(value.organization_timezone)
    && value.window_days === windowDays
    && Number.isInteger(value.evaluated_activity_count)
    && (value.evaluated_activity_count as number) >= 0
    && typeof value.is_truncated === "boolean"
    && value.is_truncated === ((value.evaluated_activity_count as number) > limit)
    && typeof value.evaluation_complete === "boolean"
    && value.evaluation_complete === !value.is_truncated;
}

function parseItem(
  value: Record<(typeof ROW_KEYS)[number], unknown>,
): ClientActivityItem {
  if (typeof value.activity_key !== "string"
    || !ACTIVITY_KEY.test(value.activity_key)
    || typeof value.activity_kind !== "string"
    || !KIND_SET.has(value.activity_kind)
    || !safeDisplayText(value.summary_text, 200)
    || !safeDisplayText(value.context_label, 200)
    || typeof value.actor_category !== "string"
    || !ACTOR_SET.has(value.actor_category)
    || !isCanonicalIsoTimestamp(value.occurred_at)) fail();

  const isRequest = value.activity_kind.startsWith("client_request_");
  if (isRequest
    ? value.destination_kind !== "client_request"
      || typeof value.destination_key !== "string"
      || !REQUEST_KEY.test(value.destination_key)
    : value.destination_kind !== null || value.destination_key !== null) fail();

  return {
    activityKey: value.activity_key,
    kind: value.activity_kind as ClientActivityKind,
    summary: value.summary_text,
    contextLabel: value.context_label,
    actorCategory: value.actor_category as ClientActivityActorCategory,
    occurredAt: value.occurred_at,
    destination: isRequest ? {
      kind: "client_request",
      key: value.destination_key as string,
    } : null,
  };
}

function metadataCoversItems(
  metadata: ClientActivityEvaluation | null,
  itemCount: number,
): boolean {
  return metadata === null || metadata.evaluatedActivityCount >= itemCount;
}

export async function loadClientActivityTimeline(
  clientId: string,
  windowDays: ClientActivityWindow = 30,
  limit = 50,
): Promise<ClientActivityItem[]> {
  if (!isCanonicalUuid(clientId)
    || !CLIENT_ACTIVITY_WINDOWS.includes(windowDays)
    || !Number.isInteger(limit)
    || limit < 1
    || limit > 50) fail();

  const context = await getCurrentContext().catch(fail);
  const rows = requireQueryArrayData(
    "Client activity timeline",
    await (context.supabase as unknown as {
      rpc: (name: string, args: Record<string, unknown>) => PromiseLike<{
        data: unknown;
        error: unknown;
      }>;
    }).rpc("get_client_activity_timeline", {
      p_org_id: context.organizationId,
      p_client_id: clientId,
      p_window_days: windowDays,
      p_limit: limit,
    }),
    limit,
  );

  let metadata: ClientActivityEvaluation | null = null;
  const parsed = rows.flatMap((raw) => {
    if (!exactEnumerable(raw)) fail();
    if (raw.activity_key === null) {
      if (rows.length !== 1
        || ROW_KEYS.slice(1, 8).some((key) => raw[key] !== null)
        || raw.organization_timezone !== null && !validTimezone(raw.organization_timezone)
        || raw.window_days !== windowDays
        || raw.evaluated_activity_count !== 0
        || raw.is_truncated !== false
        || typeof raw.evaluation_complete !== "boolean"
        || raw.evaluation_complete !== (raw.organization_timezone !== null)) fail();
      metadata = {
        organizationTimezone: raw.organization_timezone as string | null,
        windowDays,
        evaluatedActivityCount: 0,
        isTruncated: false,
        evaluationComplete: raw.evaluation_complete,
      };
      return [];
    }
    if (!validMetadata(raw, windowDays, limit)) fail();
    const item = parseItem(raw);
    const rowMetadata: ClientActivityEvaluation = {
      organizationTimezone: raw.organization_timezone,
      windowDays,
      evaluatedActivityCount: raw.evaluated_activity_count,
      isTruncated: raw.is_truncated,
      evaluationComplete: raw.evaluation_complete,
    };
    if (metadata && JSON.stringify(metadata) !== JSON.stringify(rowMetadata)) fail();
    metadata = rowMetadata;
    return [item];
  });

  if (new Set(parsed.map((item) => item.activityKey)).size !== parsed.length
    || parsed.some((item, index) => index > 0
      && (Date.parse(parsed[index - 1].occurredAt) < Date.parse(item.occurredAt)
        || parsed[index - 1].occurredAt === item.occurredAt
          && parsed[index - 1].activityKey > item.activityKey))
    || !metadataCoversItems(metadata, parsed.length)) fail();

  evaluations.set(parsed, metadata ?? {
    organizationTimezone: null,
    windowDays,
    evaluatedActivityCount: 0,
    isTruncated: false,
    evaluationComplete: false,
  });
  return parsed;
}

export function clientActivityEvaluation(
  items: ClientActivityItem[],
): ClientActivityEvaluation {
  return evaluations.get(items) ?? {
    organizationTimezone: null,
    windowDays: 30,
    evaluatedActivityCount: items.length,
    isTruncated: false,
    evaluationComplete: false,
  };
}

import "server-only";

import { hasExactOwnDataKeys } from "@/lib/validation";

const ITEM_KEY = /^msp1_[0-9a-f]{64}$/;
const SAFE_TEXT_UNITS = 240;
const UNSAFE_PRESENTATION = /[<>\u0000-\u001f\u007f-\u009f]|\p{Cf}/u;
const UUID_IN_TEXT = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/iu;
const INTERNAL_TOKEN = /(?:msp1_[0-9a-f]{64}|org1_[0-9a-f]{64}|[0-9a-f]{64}|organization_id|membership_id|relationship_id|assignment_id|operation_id|storage\/)/iu;

export const PORTFOLIO_QUEUES = [
  "human_action_required",
  "upcoming",
  "recently_completed",
] as const;
export const PORTFOLIO_URGENCIES = [
  "overdue",
  "due_today",
  "upcoming",
  "recent",
] as const;

export type PortfolioQueue = typeof PORTFOLIO_QUEUES[number];
export type PortfolioUrgency = typeof PORTFOLIO_URGENCIES[number];

type RpcClient = {
  rpc: (name: string, args?: Record<string, unknown>) => PromiseLike<{
    data: unknown;
    error: unknown;
  }>;
};

export class ManagedClientPortfolioQueryError extends Error {
  constructor() {
    super("MANAGED_CLIENT_PORTFOLIO_QUERY_FAILED");
    this.name = "ManagedClientPortfolioQueryError";
  }
}

export type ManagedClientPortfolioItem = {
  itemKey: string;
  queue: PortfolioQueue;
  urgency: PortfolioUrgency;
  responsibility: "provider_operator";
  managedClientName: string;
  clientName: string;
  serviceName: string;
  workTitle: string;
  reason: string;
  assignedOperatorName: string;
  scheduledOn: string;
};

export type ManagedClientPortfolio = {
  items: ManagedClientPortfolioItem[];
  evaluatedRelationshipCount: number;
  evaluatedServiceQueueCount: number;
  isTruncated: boolean;
  evaluationComplete: boolean;
  resultsComplete: boolean;
};

export type ManagedClientPortfolioFocus = ManagedClientPortfolioItem & {
  canResolve: boolean;
  isCurrent: boolean;
};

const ROW_KEYS = [
  "item_key", "queue_code", "urgency_code", "responsibility_code",
  "managed_client_name", "client_name", "service_name", "work_title",
  "reason", "assigned_operator_name", "scheduled_on",
  "evaluated_relationship_count", "evaluated_service_queue_count",
  "is_truncated", "evaluation_complete",
] as const;

const FOCUS_KEYS = [
  "item_key", "queue_code", "urgency_code", "responsibility_code",
  "managed_client_name", "client_name", "service_name", "work_title",
  "reason", "assigned_operator_name", "scheduled_on", "can_resolve",
  "is_current",
] as const;

function fail(): never {
  throw new ManagedClientPortfolioQueryError();
}

function isKnown<T extends string>(value: unknown, values: readonly T[]): value is T {
  return typeof value === "string" && values.includes(value as T);
}

function safeText(value: unknown): string {
  if (typeof value !== "string") return fail();
  const normalized = value.normalize("NFKC").trim();
  if ([...normalized].length < 1
    || [...normalized].length > SAFE_TEXT_UNITS
    || UNSAFE_PRESENTATION.test(normalized)
    || UUID_IN_TEXT.test(normalized)
    || INTERNAL_TOKEN.test(normalized)) return fail();
  return normalized;
}

function canonicalDate(value: unknown): value is string {
  if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}$/u.test(value)) return false;
  const date = new Date(`${value}T00:00:00.000Z`);
  return !Number.isNaN(date.valueOf()) && date.toISOString().slice(0, 10) === value;
}

function count(value: unknown): number {
  if (typeof value !== "number" || !Number.isSafeInteger(value) || value < 0 || value > 10_000) {
    return fail();
  }
  return value;
}

function parseItem(row: Record<string, unknown>): ManagedClientPortfolioItem {
  if (typeof row.item_key !== "string" || !ITEM_KEY.test(row.item_key)
    || !isKnown(row.queue_code, PORTFOLIO_QUEUES)
    || !isKnown(row.urgency_code, PORTFOLIO_URGENCIES)
    || row.responsibility_code !== "provider_operator"
    || !canonicalDate(row.scheduled_on)) return fail();
  if ((row.queue_code === "human_action_required"
      && row.urgency_code !== "overdue" && row.urgency_code !== "due_today")
    || (row.queue_code === "upcoming" && row.urgency_code !== "upcoming")
    || (row.queue_code === "recently_completed" && row.urgency_code !== "recent")) return fail();
  return {
    itemKey: row.item_key,
    queue: row.queue_code,
    urgency: row.urgency_code,
    responsibility: "provider_operator",
    managedClientName: safeText(row.managed_client_name),
    clientName: safeText(row.client_name),
    serviceName: safeText(row.service_name),
    workTitle: safeText(row.work_title),
    reason: safeText(row.reason),
    assignedOperatorName: safeText(row.assigned_operator_name),
    scheduledOn: row.scheduled_on,
  };
}

export async function loadManagedClientPortfolio(
  supabase: RpcClient,
  limit = 100,
): Promise<ManagedClientPortfolio> {
  if (!Number.isSafeInteger(limit) || limit < 1 || limit > 200) return fail();
  const result = await supabase.rpc("get_managed_client_portfolio", { p_limit: limit });
  if (result.error || !Array.isArray(result.data)
    || result.data.length < 1 || result.data.length > limit) return fail();

  let metadata: Pick<ManagedClientPortfolio,
    "evaluatedRelationshipCount" | "evaluatedServiceQueueCount"
    | "isTruncated" | "evaluationComplete"> | null = null;
  const items: ManagedClientPortfolioItem[] = [];
  for (const value of result.data) {
    if (!hasExactOwnDataKeys(value, ROW_KEYS)
      || typeof value.is_truncated !== "boolean"
      || typeof value.evaluation_complete !== "boolean") return fail();
    const current = {
      evaluatedRelationshipCount: count(value.evaluated_relationship_count),
      evaluatedServiceQueueCount: count(value.evaluated_service_queue_count),
      isTruncated: value.is_truncated,
      evaluationComplete: value.evaluation_complete,
    };
    if (current.isTruncated && current.evaluationComplete) return fail();
    if (metadata && JSON.stringify(metadata) !== JSON.stringify(current)) return fail();
    metadata = current;
    if (value.item_key === null) {
      if (result.data.length !== 1 || ROW_KEYS.slice(1, 11).some((key) => value[key] !== null)) {
        return fail();
      }
      continue;
    }
    items.push(parseItem(value));
  }
  if (!metadata || new Set(items.map((item) => item.itemKey)).size !== items.length) return fail();
  return {
    items,
    ...metadata,
    resultsComplete: metadata.evaluationComplete && !metadata.isTruncated,
  };
}

export async function loadManagedClientPortfolioFocus(
  supabase: RpcClient,
  itemKey: string,
): Promise<ManagedClientPortfolioFocus | null> {
  if (!ITEM_KEY.test(itemKey)) return fail();
  const result = await supabase.rpc("get_managed_client_portfolio_focus", {
    p_item_key: itemKey,
  });
  if (result.error || !Array.isArray(result.data) || result.data.length > 1) return fail();
  if (result.data.length === 0) return null;
  const row = result.data[0];
  if (!hasExactOwnDataKeys(row, FOCUS_KEYS)
    || typeof row.can_resolve !== "boolean"
    || typeof row.is_current !== "boolean") return fail();
  return { ...parseItem(row), canResolve: row.can_resolve, isCurrent: row.is_current };
}

export function isManagedPortfolioItemKey(value: unknown): value is string {
  return typeof value === "string" && ITEM_KEY.test(value);
}

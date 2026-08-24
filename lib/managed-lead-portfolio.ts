import "server-only";

import { hasExactOwnDataKeys } from "@/lib/validation";

const ITEM_KEY = /^msp1_[0-9a-f]{64}$/;
const DATE = /^(\d{4})-(\d{2})-(\d{2})$/;
const UNSAFE_TEXT = /[<>\p{Cc}\p{Cf}]/u;
const UUID_IN_TEXT = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/iu;
const INTERNAL_TEXT = /(?:msp1_[0-9a-f]{64}|organization_id|membership_id|relationship_id|assignment_id|operation_id|sqlstate|storage\/)/iu;

const ROW_KEYS = [
  "item_key", "queue_code", "urgency_code", "responsibility_code",
  "managed_client_name", "business_name", "source_label", "attention_code",
  "assigned_operator_name", "lead_stage", "next_follow_up_on", "evaluated_relationship_count",
  "evaluated_lead_count", "is_applicable", "is_truncated",
  "evaluation_complete",
] as const;

export type ManagedLeadPortfolioItem = {
  itemKey: string;
  queue: "human_action_required" | "upcoming";
  urgency: "overdue" | "due_today" | "upcoming";
  responsibility: "provider_operator";
  managedClientName: string;
  businessName: string;
  sourceLabel: string;
  attention: "new_lead" | "first_contact_overdue" | "follow_up_upcoming"
    | "follow_up_overdue" | "qualified_sales_action_required";
  assignedOperatorName: string;
  stage: "new" | "follow_up" | "qualified";
  nextFollowUpOn: string;
};

export type ManagedLeadPortfolio = {
  items: ManagedLeadPortfolioItem[];
  evaluatedRelationshipCount: number;
  evaluatedLeadCount: number;
  isApplicable: boolean;
  isTruncated: boolean;
  evaluationComplete: boolean;
  resultsComplete: boolean;
};

type RpcClient = {
  rpc: (name: string, args?: Record<string, unknown>) => PromiseLike<{
    data: unknown;
    error: unknown;
  }>;
};

export class ManagedLeadPortfolioQueryError extends Error {
  constructor() {
    super("Managed Lead attention could not be loaded.");
    this.name = "ManagedLeadPortfolioQueryError";
  }
}

function fail(): never {
  throw new ManagedLeadPortfolioQueryError();
}

function exact(value: unknown): value is Record<string, unknown> {
  if (!hasExactOwnDataKeys(value, ROW_KEYS)) return false;
  const descriptors = Object.getOwnPropertyDescriptors(value);
  return ROW_KEYS.every((key) => descriptors[key]?.enumerable === true
    && !("get" in descriptors[key] || "set" in descriptors[key]));
}

function safeText(value: unknown, maximum = 160): string {
  if (typeof value !== "string" || value !== value.normalize("NFKC").trim()
    || [...value].length < 1 || [...value].length > maximum
    || UNSAFE_TEXT.test(value) || UUID_IN_TEXT.test(value)
    || INTERNAL_TEXT.test(value)) return fail();
  return value;
}

function count(value: unknown): number {
  if (typeof value !== "number" || !Number.isSafeInteger(value)
    || value < 0 || value > 10_000) return fail();
  return value;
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

function parseItem(row: Record<string, unknown>): ManagedLeadPortfolioItem {
  if (typeof row.item_key !== "string" || !ITEM_KEY.test(row.item_key)
    || !["human_action_required", "upcoming"].includes(String(row.queue_code))
    || !["overdue", "due_today", "upcoming"].includes(String(row.urgency_code))
    || row.responsibility_code !== "provider_operator"
    || ![
      "new_lead", "first_contact_overdue", "follow_up_upcoming",
      "follow_up_overdue", "qualified_sales_action_required",
    ].includes(String(row.attention_code))
    || !["new", "follow_up", "qualified"].includes(String(row.lead_stage))
    || !canonicalDate(row.next_follow_up_on)
    || (row.queue_code === "human_action_required"
      && !["overdue", "due_today", "upcoming"].includes(String(row.urgency_code)))
    || (row.queue_code === "upcoming" && row.urgency_code !== "upcoming")) return fail();
  return {
    itemKey: row.item_key,
    queue: row.queue_code as ManagedLeadPortfolioItem["queue"],
    urgency: row.urgency_code as ManagedLeadPortfolioItem["urgency"],
    responsibility: "provider_operator",
    managedClientName: safeText(row.managed_client_name),
    businessName: safeText(row.business_name),
    sourceLabel: safeText(row.source_label, 80),
    attention: row.attention_code as ManagedLeadPortfolioItem["attention"],
    assignedOperatorName: safeText(row.assigned_operator_name),
    stage: row.lead_stage as ManagedLeadPortfolioItem["stage"],
    nextFollowUpOn: row.next_follow_up_on,
  };
}

export async function loadManagedLeadPortfolio(
  supabase: RpcClient,
  limit = 100,
): Promise<ManagedLeadPortfolio> {
  if (!Number.isSafeInteger(limit) || limit < 1 || limit > 200) return fail();
  const result = await supabase.rpc("get_managed_lead_portfolio", { p_limit: limit });
  if (result.error || !Array.isArray(result.data)
    || result.data.length < 1 || result.data.length > limit) return fail();

  let metadata: Omit<ManagedLeadPortfolio, "items" | "resultsComplete"> | null = null;
  const items: ManagedLeadPortfolioItem[] = [];
  for (const row of result.data) {
    if (!exact(row)
      || typeof row.is_applicable !== "boolean"
      || typeof row.is_truncated !== "boolean"
      || typeof row.evaluation_complete !== "boolean") return fail();
    const current = {
      evaluatedRelationshipCount: count(row.evaluated_relationship_count),
      evaluatedLeadCount: count(row.evaluated_lead_count),
      isApplicable: row.is_applicable,
      isTruncated: row.is_truncated,
      evaluationComplete: row.evaluation_complete,
    };
    if (current.isApplicable !== (current.evaluatedRelationshipCount > 0)
      || (!current.isApplicable && (current.evaluatedLeadCount !== 0
        || current.isTruncated || !current.evaluationComplete))
      || (current.isTruncated && current.evaluationComplete)
      || (metadata && JSON.stringify(metadata) !== JSON.stringify(current))) return fail();
    metadata = current;

    if (row.item_key === null) {
      if (result.data.length !== 1 || ROW_KEYS.slice(1, 11).some((key) => row[key] !== null)) {
        return fail();
      }
    } else {
      if (!current.isApplicable) return fail();
      items.push(parseItem(row));
    }
  }
  if (!metadata || new Set(items.map((item) => item.itemKey)).size !== items.length) return fail();
  return {
    items,
    ...metadata,
    resultsComplete: !metadata.isApplicable
      || (metadata.evaluationComplete && !metadata.isTruncated),
  };
}

export function isManagedLeadPortfolioItemKey(value: unknown): value is string {
  return typeof value === "string" && ITEM_KEY.test(value);
}

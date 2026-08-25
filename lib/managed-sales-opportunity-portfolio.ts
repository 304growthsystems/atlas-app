import "server-only";

import { hasExactOwnDataKeys, isCanonicalIsoTimestamp } from "@/lib/validation";

const ITEM_KEY = /^msp1_[0-9a-f]{64}$/u;
const UNSAFE_TEXT = /[<>\p{Cc}\p{Cf}]/u;
const UUID_TEXT = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/iu;
const INTERNAL_TEXT = /(?:msp1_|organization_id|membership_id|relationship_id|assignment_id|operation_id|sqlstate|storage\/)/iu;
const ROW_KEYS = [
  "item_key", "queue_code", "urgency_code", "responsibility_code",
  "managed_client_name", "party_name", "opportunity_title", "opportunity_stage",
  "owner_name", "next_action", "next_action_due_at", "primary_service_name",
  "correlation_code", "evaluated_relationship_count", "evaluated_opportunity_count",
  "is_applicable", "is_truncated", "evaluation_complete",
] as const;

export type ManagedSalesOpportunityPortfolioItem = {
  itemKey: string;
  queue: "human_action_required" | "sales_action_required";
  urgency: "overdue" | "due_today" | "upcoming";
  responsibility: "provider_operator";
  managedClientName: string;
  partyName: string;
  title: string;
  stage: "new" | "qualified" | "proposal" | "decision";
  ownerName: string;
  nextAction: string;
  nextActionDueAt: string;
  primaryServiceName: string | null;
  correlation: "standalone" | "converted_lead";
};

export type ManagedSalesOpportunityPortfolio = {
  items: ManagedSalesOpportunityPortfolioItem[];
  evaluatedRelationshipCount: number;
  evaluatedOpportunityCount: number;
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

export class ManagedSalesOpportunityPortfolioQueryError extends Error {
  constructor() {
    super("Managed Opportunity attention could not be loaded.");
    this.name = "ManagedSalesOpportunityPortfolioQueryError";
  }
}

function fail(): never {
  throw new ManagedSalesOpportunityPortfolioQueryError();
}

function exact(value: unknown): value is Record<string, unknown> {
  if (!hasExactOwnDataKeys(value, ROW_KEYS)) return false;
  const descriptors = Object.getOwnPropertyDescriptors(value);
  return ROW_KEYS.every((key) => descriptors[key]?.enumerable === true
    && !("get" in descriptors[key] || "set" in descriptors[key]));
}

function safeText(value: unknown, maximum = 500): string {
  if (typeof value !== "string" || value !== value.normalize("NFKC").trim()
    || [...value].length < 1 || [...value].length > maximum
    || UNSAFE_TEXT.test(value) || UUID_TEXT.test(value)
    || INTERNAL_TEXT.test(value)) return fail();
  return value;
}

function count(value: unknown): number {
  if (typeof value !== "number" || !Number.isSafeInteger(value)
    || value < 0 || value > 10_000) return fail();
  return value;
}

function parseItem(row: Record<string, unknown>): ManagedSalesOpportunityPortfolioItem {
  if (typeof row.item_key !== "string" || !ITEM_KEY.test(row.item_key)
    || !["human_action_required", "sales_action_required"].includes(String(row.queue_code))
    || !["overdue", "due_today", "upcoming"].includes(String(row.urgency_code))
    || row.responsibility_code !== "provider_operator"
    || !["new", "qualified", "proposal", "decision"].includes(String(row.opportunity_stage))
    || !isCanonicalIsoTimestamp(row.next_action_due_at)
    || !["standalone", "converted_lead"].includes(String(row.correlation_code))
    || (row.opportunity_stage === "new") !== (row.queue_code === "human_action_required")
    || !(row.primary_service_name === null || typeof row.primary_service_name === "string")) {
    return fail();
  }
  return {
    itemKey: row.item_key,
    queue: row.queue_code as ManagedSalesOpportunityPortfolioItem["queue"],
    urgency: row.urgency_code as ManagedSalesOpportunityPortfolioItem["urgency"],
    responsibility: "provider_operator",
    managedClientName: safeText(row.managed_client_name, 160),
    partyName: safeText(row.party_name, 160),
    title: safeText(row.opportunity_title, 160),
    stage: row.opportunity_stage as ManagedSalesOpportunityPortfolioItem["stage"],
    ownerName: safeText(row.owner_name, 160),
    nextAction: safeText(row.next_action),
    nextActionDueAt: row.next_action_due_at as string,
    primaryServiceName: row.primary_service_name === null
      ? null : safeText(row.primary_service_name, 160),
    correlation: row.correlation_code as ManagedSalesOpportunityPortfolioItem["correlation"],
  };
}

export async function loadManagedSalesOpportunityPortfolio(
  supabase: RpcClient,
  limit = 100,
): Promise<ManagedSalesOpportunityPortfolio> {
  if (!Number.isSafeInteger(limit) || limit < 1 || limit > 200) return fail();
  const result = await supabase.rpc("get_managed_sales_opportunity_portfolio", {
    p_limit: limit,
  });
  if (result.error || !Array.isArray(result.data)
    || result.data.length < 1 || result.data.length > limit) return fail();

  let metadata: Omit<ManagedSalesOpportunityPortfolio, "items" | "resultsComplete"> | null = null;
  const items: ManagedSalesOpportunityPortfolioItem[] = [];
  for (const row of result.data) {
    if (!exact(row) || typeof row.is_applicable !== "boolean"
      || typeof row.is_truncated !== "boolean"
      || typeof row.evaluation_complete !== "boolean") return fail();
    const current = {
      evaluatedRelationshipCount: count(row.evaluated_relationship_count),
      evaluatedOpportunityCount: count(row.evaluated_opportunity_count),
      isApplicable: row.is_applicable,
      isTruncated: row.is_truncated,
      evaluationComplete: row.evaluation_complete,
    };
    if (current.isApplicable !== (current.evaluatedRelationshipCount > 0)
      || (!current.isApplicable && (current.evaluatedOpportunityCount !== 0
        || current.isTruncated || !current.evaluationComplete))
      || (current.isTruncated && current.evaluationComplete)
      || (metadata && JSON.stringify(metadata) !== JSON.stringify(current))) return fail();
    metadata = current;
    if (row.item_key === null) {
      if (result.data.length !== 1 || ROW_KEYS.slice(1, 13).some((key) => row[key] !== null)) {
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

export function isManagedSalesOpportunityPortfolioItemKey(value: unknown): value is string {
  return typeof value === "string" && ITEM_KEY.test(value);
}

import "server-only";

import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError } from "@/lib/query";
import { hasExactOwnDataKeys } from "@/lib/validation";

const OPAQUE_KEY = /^msp1_[0-9a-f]{64}$/u;
const UNSAFE_TEXT = /[<>\p{Cc}\p{Cf}]/u;
const UUID_TEXT = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/iu;
const INTERNAL_TEXT = /(?:msp1_|organization_id|membership_id|relationship_id|assignment_id|operation_id|sqlstate|storage\/)/iu;
const CLIENT_ROW_KEYS = [
  "opportunity_key", "opportunity_title", "client_name", "won_version",
  "decision_outcome", "sold_service_count", "handoff_count", "attention_code",
  "operational_details_available",
  "evaluated_count", "is_truncated", "evaluation_complete",
] as const;
const PROVIDER_ROW_KEYS = [
  "item_key", "opportunity_title", "managed_client_name", "won_version",
  "decision_outcome", "attention_code", "operational_details_available",
  "sold_service_count", "resolved_service_count", "evaluated_relationship_count",
  "evaluated_opportunity_count", "is_applicable", "is_truncated",
  "evaluation_complete",
] as const;

export type WonSaleOnboardingPortfolioItem = {
  opportunityKey: string;
  opportunityTitle: string;
  clientName: string;
  wonVersion: number;
  state: "decision_required" | "services_confirmed" | "partially_handed_off";
  soldServiceCount: number;
  handoffCount: number | null;
  operationalDetailsAvailable: boolean;
};

export type ProviderWonSaleOnboardingPortfolioItem = {
  itemKey: string;
  opportunityTitle: string;
  clientName: string;
  wonVersion: number;
  state: "decision_required" | "services_confirmed" | "partially_handed_off";
  soldServiceCount: number | null;
  handoffCount: number | null;
  operationalDetailsAvailable: boolean;
};

export type WonSaleOnboardingPortfolio = {
  items: WonSaleOnboardingPortfolioItem[];
  evaluatedCount: number;
  isTruncated: boolean;
  evaluationComplete: boolean;
  resultsComplete: boolean;
};

export type ProviderWonSaleOnboardingPortfolio = {
  items: ProviderWonSaleOnboardingPortfolioItem[];
  evaluatedRelationshipCount: number;
  evaluatedOpportunityCount: number;
  isApplicable: boolean;
  isTruncated: boolean;
  evaluationComplete: boolean;
  resultsComplete: boolean;
};

type RpcClient = {
  rpc: (name: string, args: Record<string, unknown>) => PromiseLike<{
    data: unknown;
    error: unknown;
  }>;
};

export class WonSaleOnboardingPortfolioQueryError extends ApplicationQueryError {
  constructor() {
    super("Won-Sale onboarding attention");
    this.message = "Won-Sale onboarding attention could not be loaded.";
    this.name = "WonSaleOnboardingPortfolioQueryError";
  }
}

function fail(): never {
  throw new WonSaleOnboardingPortfolioQueryError();
}

function exact(value: unknown, keys: readonly string[]): value is Record<string, unknown> {
  if (!hasExactOwnDataKeys(value, keys)) return false;
  const descriptors = Object.getOwnPropertyDescriptors(value);
  return keys.every((key) => descriptors[key]?.enumerable === true
    && !("get" in descriptors[key] || "set" in descriptors[key]));
}

function safeText(value: unknown, maximum = 160): value is string {
  return typeof value === "string"
    && value === value.normalize("NFKC").trim()
    && [...value].length >= 1
    && [...value].length <= maximum
    && !UNSAFE_TEXT.test(value)
    && !UUID_TEXT.test(value)
    && !INTERNAL_TEXT.test(value);
}

function count(value: unknown): value is number {
  return typeof value === "number" && Number.isSafeInteger(value)
    && value >= 0 && value <= 10_000;
}

function metadata(row: Record<string, unknown>) {
  if (!count(row.evaluated_count)
    || typeof row.is_truncated !== "boolean"
    || typeof row.evaluation_complete !== "boolean"
    || row.is_truncated === row.evaluation_complete) fail();
  return {
    evaluatedCount: row.evaluated_count,
    isTruncated: row.is_truncated,
    evaluationComplete: row.evaluation_complete,
  };
}

function parseItem(
  row: Record<string, unknown>,
  key: string,
): WonSaleOnboardingPortfolioItem {
  if (!OPAQUE_KEY.test(key)
    || !safeText(row.opportunity_title) || !safeText(row.client_name)
    || !count(row.won_version) || row.won_version < 1
    || !count(row.sold_service_count)
    || typeof row.operational_details_available !== "boolean"
    || !((row.operational_details_available && count(row.handoff_count))
      || (!row.operational_details_available && row.handoff_count === null))
    || (typeof row.handoff_count === "number"
      && row.handoff_count > row.sold_service_count)
    || !["decision_required", "service_handoff_required"].includes(String(row.attention_code))) fail();

  if (row.attention_code === "decision_required") {
    if (row.decision_outcome !== null || row.sold_service_count !== 0
      || (row.operational_details_available && row.handoff_count !== 0)
      || (!row.operational_details_available && row.handoff_count !== null)) fail();
    return {
      opportunityKey: key,
      opportunityTitle: row.opportunity_title,
      clientName: row.client_name,
      wonVersion: row.won_version,
      state: "decision_required",
      soldServiceCount: 0,
      handoffCount: row.handoff_count as number | null,
      operationalDetailsAvailable: row.operational_details_available,
    };
  }

  if (row.decision_outcome !== "services_confirmed"
    || row.sold_service_count < 1
    || (typeof row.handoff_count === "number"
      && row.handoff_count >= row.sold_service_count)) fail();
  return {
    opportunityKey: key,
    opportunityTitle: row.opportunity_title,
    clientName: row.client_name,
    wonVersion: row.won_version,
    state: typeof row.handoff_count === "number" && row.handoff_count > 0
      ? "partially_handed_off" : "services_confirmed",
    soldServiceCount: row.sold_service_count,
    handoffCount: row.handoff_count as number | null,
    operationalDetailsAvailable: row.operational_details_available,
  };
}

export async function loadWonSaleOnboardingPortfolio(
  limit = 100,
): Promise<WonSaleOnboardingPortfolio> {
  if (!Number.isSafeInteger(limit) || limit < 1 || limit > 200) fail();
  const { organizationId, supabase } = await getCurrentContext();
  const result = await (supabase as unknown as RpcClient).rpc(
    "get_managed_won_sale_onboarding_portfolio",
    { p_org_id: organizationId, p_limit: limit },
  );
  if (result.error || !Array.isArray(result.data)
    || result.data.length < 1 || result.data.length > limit) fail();

  let projection: ReturnType<typeof metadata> | null = null;
  const items: WonSaleOnboardingPortfolioItem[] = [];
  const keys = new Set<string>();
  for (const value of result.data) {
    if (!exact(value, CLIENT_ROW_KEYS)) fail();
    const current = metadata(value);
    if (projection && JSON.stringify(projection) !== JSON.stringify(current)) fail();
    projection = current;
    if (value.opportunity_key === null) {
      if (result.data.length !== 1 || current.evaluatedCount !== 0
        || value.opportunity_title !== null || value.client_name !== null
        || value.won_version !== null || value.decision_outcome !== null
        || value.sold_service_count !== 0
        || typeof value.operational_details_available !== "boolean"
        || (value.operational_details_available
          ? value.handoff_count !== 0 : value.handoff_count !== null)
        || value.attention_code !== null) fail();
      continue;
    }
    if (typeof value.opportunity_key !== "string") fail();
    const item = parseItem(value, value.opportunity_key);
    if (keys.has(item.opportunityKey)) fail();
    keys.add(item.opportunityKey);
    items.push(item);
  }
  if (!projection || projection.evaluatedCount < items.length
    || projection.isTruncated !== (projection.evaluatedCount > limit)) fail();
  return {
    items,
    ...projection,
    resultsComplete: projection.evaluationComplete && !projection.isTruncated,
  };
}

export async function loadProviderWonSaleOnboardingPortfolio(
  supabase: RpcClient,
  limit = 100,
): Promise<ProviderWonSaleOnboardingPortfolio> {
  if (!Number.isSafeInteger(limit) || limit < 1 || limit > 200) fail();
  const result = await supabase.rpc("get_provider_won_sale_onboarding_portfolio", {
    p_limit: limit,
  });
  if (result.error || !Array.isArray(result.data)
    || result.data.length < 1 || result.data.length > limit) fail();

  let providerMetadata: {
    evaluatedRelationshipCount: number;
    evaluatedOpportunityCount: number;
    isApplicable: boolean;
    isTruncated: boolean;
    evaluationComplete: boolean;
  } | null = null;
  const items: ProviderWonSaleOnboardingPortfolioItem[] = [];
  const keys = new Set<string>();
  for (const value of result.data) {
    if (!exact(value, PROVIDER_ROW_KEYS)
      || !count(value.evaluated_relationship_count)
      || !count(value.evaluated_opportunity_count)
      || typeof value.is_applicable !== "boolean"
      || typeof value.is_truncated !== "boolean"
      || typeof value.evaluation_complete !== "boolean") fail();
    const current = {
      evaluatedRelationshipCount: value.evaluated_relationship_count,
      evaluatedOpportunityCount: value.evaluated_opportunity_count,
      isApplicable: value.is_applicable,
      isTruncated: value.is_truncated,
      evaluationComplete: value.evaluation_complete,
    };
    if ((current.isTruncated && current.evaluationComplete)
      || (!current.isApplicable && current.isTruncated)
      || (providerMetadata
        && JSON.stringify(providerMetadata) !== JSON.stringify(current))) fail();
    providerMetadata = current;
    if (value.item_key === null) {
      if (result.data.length !== 1
        || PROVIDER_ROW_KEYS.slice(1, 6).some((key) => value[key] !== null)
        || value.operational_details_available !== false
        || PROVIDER_ROW_KEYS.slice(7, 9).some((key) => value[key] !== null)) fail();
      continue;
    }
    if (!current.isApplicable || typeof value.item_key !== "string") fail();
    if (!OPAQUE_KEY.test(value.item_key)
      || !safeText(value.opportunity_title) || !safeText(value.managed_client_name)
      || !count(value.won_version) || value.won_version < 1
      || typeof value.operational_details_available !== "boolean"
      || !["decision_required", "service_delivery_scope_required",
        "service_handoff_partial", "service_handoff_required"].includes(
        String(value.attention_code),
      )) fail();
    const operational = value.operational_details_available;
    const decisionRequired = value.attention_code === "decision_required";
    if (decisionRequired) {
      if (value.decision_outcome !== null || value.sold_service_count !== null
        || !(value.resolved_service_count === null
          || (operational && value.resolved_service_count === 0))) fail();
    } else if (value.decision_outcome !== "services_confirmed"
      || (operational && (!count(value.sold_service_count)
        || value.sold_service_count < 1 || !count(value.resolved_service_count)
        || value.resolved_service_count >= value.sold_service_count
        || (value.attention_code === "service_handoff_partial")
          !== (value.resolved_service_count > 0)))
      || (!operational && (value.sold_service_count !== null
        || value.resolved_service_count !== null
        || value.attention_code !== "service_delivery_scope_required"))) fail();
    const item: ProviderWonSaleOnboardingPortfolioItem = {
      itemKey: value.item_key,
      opportunityTitle: value.opportunity_title,
      clientName: value.managed_client_name,
      wonVersion: value.won_version,
      state: decisionRequired ? "decision_required"
        : value.attention_code === "service_handoff_partial"
          ? "partially_handed_off" : "services_confirmed",
      soldServiceCount: value.sold_service_count as number | null,
      handoffCount: value.resolved_service_count as number | null,
      operationalDetailsAvailable: operational,
    };
    if (keys.has(value.item_key)) fail();
    keys.add(value.item_key);
    items.push(item);
  }
  if (!providerMetadata || providerMetadata.evaluatedOpportunityCount < items.length) fail();
  return {
    items,
    ...providerMetadata,
    resultsComplete: providerMetadata.evaluationComplete
      && !providerMetadata.isTruncated,
  };
}

export function isWonSaleOnboardingPortfolioItemKey(value: unknown): value is string {
  return typeof value === "string" && OPAQUE_KEY.test(value);
}

import "server-only";

export type RenewalCandidate = {
  candidateKey: string;
  advertiserName: string;
  sourceCampaignName: string;
  completedAt: string;
  suggestedOwnerName: string;
  queueScope: "personal" | "organization";
  hasOutstandingReceivable: boolean;
};

export type ActiveRenewalOpportunity = {
  opportunityKey: string;
  advertiserName: string;
  sourceCampaignName: string;
  stage:
    | "new_lead"
    | "contacted"
    | "follow_up"
    | "interested"
    | "proposal_sent"
    | "reserved"
    | "renewal_due";
  nextFollowUpOn: string;
  assignedOwnerName: string;
  campaignKey: string | null;
};

export type RenewalPipeline = {
  candidates: RenewalCandidate[];
  activeOpportunities: ActiveRenewalOpportunity[];
};

type InternalRole =
  | "owner"
  | "administrator"
  | "finance"
  | "sales_manager"
  | "salesperson"
  | "designer";

const CANDIDATE_KEYS = [
  "advertiser_name",
  "can_create",
  "candidate_key",
  "completed_at",
  "has_outstanding_receivable",
  "queue_scope",
  "source_campaign_name",
  "suggested_owner_name",
] as const;
const OPPORTUNITY_KEYS = [
  "advertiser_name", "campaign_key",
  "assigned_owner_name",
  "next_follow_up_on",
  "opportunity_key",
  "source_campaign_name",
  "stage",
] as const;
const CANDIDATE_KEY = /^ccn1_[0-9a-f]{64}$/;
const OPPORTUNITY_KEY = /^cc1_[0-9a-f]{64}$/;
const CAMPAIGN_KEY = /^ccn1_[0-9a-f]{64}$/;
const CANONICAL_DATE = /^(\d{4})-(\d{2})-(\d{2})$/;
const EXPLICIT_OFFSET_TIMESTAMP = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?(?:Z|[+-]\d{2}:\d{2})$/;
const UUID_IN_TEXT = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/i;
const UNSAFE_TEXT = /[\u0000-\u001f\u007f-\u009f]|(?:https?:\/\/|www\.)|(?:sqlstate|organization_id|membership_id|storage_object|receipt_id|allocation_id|waiver_id)/i;
const ACTIVE_STAGES = new Set<ActiveRenewalOpportunity["stage"]>([
  "new_lead",
  "contacted",
  "follow_up",
  "interested",
  "proposal_sent",
  "reserved",
  "renewal_due",
]);
const INTERNAL_ROLES = new Set<InternalRole>([
  "owner",
  "administrator",
  "finance",
  "sales_manager",
  "salesperson",
  "designer",
]);

export class RenewalPipelineQueryError extends Error {
  constructor() {
    super("Renewal pipeline could not be loaded.");
    this.name = "RenewalPipelineQueryError";
  }
}

function exactDataRecord(
  value: unknown,
  keys: readonly string[],
): value is Record<string, unknown> {
  if (typeof value !== "object" || value === null) return false;
  const prototype = Object.getPrototypeOf(value);
  if (prototype !== Object.prototype && prototype !== null) return false;
  if (Object.getOwnPropertySymbols(value).length !== 0) return false;
  const names = Object.getOwnPropertyNames(value);
  if (names.length !== keys.length || !names.every((name) => keys.includes(name))) {
    return false;
  }
  return names.every((name) => {
    const descriptor = Object.getOwnPropertyDescriptor(value, name);
    return descriptor !== undefined && "value" in descriptor && descriptor.enumerable;
  });
}

function safeText(value: unknown, maximum: number): value is string {
  return typeof value === "string"
    && [...value].length >= 1
    && [...value].length <= maximum
    && value.trim() === value
    && !UUID_IN_TEXT.test(value)
    && !UNSAFE_TEXT.test(value);
}

function canonicalDate(value: unknown): value is string {
  if (typeof value !== "string") return false;
  const match = CANONICAL_DATE.exec(value);
  if (!match) return false;
  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  const date = new Date(0);
  date.setUTCFullYear(year, month - 1, day);
  date.setUTCHours(0, 0, 0, 0);
  return year >= 1
    && date.getUTCFullYear() === year
    && date.getUTCMonth() === month - 1
    && date.getUTCDate() === day;
}

function explicitTimestamp(value: unknown): value is string {
  return typeof value === "string"
    && EXPLICIT_OFFSET_TIMESTAMP.test(value)
    && Number.isFinite(Date.parse(value));
}

function validateCandidates(
  value: unknown,
  limit: number,
  role: InternalRole,
): RenewalCandidate[] {
  if (!Array.isArray(value) || value.length > limit) throw new RenewalPipelineQueryError();
  if ((role === "finance" || role === "designer") && value.length !== 0) {
    throw new RenewalPipelineQueryError();
  }
  const keys = new Set<string>();
  let previousTimestamp = Number.NEGATIVE_INFINITY;

  return value.map((candidate) => {
    if (!exactDataRecord(candidate, CANDIDATE_KEYS)
      || !CANDIDATE_KEY.test(String(candidate.candidate_key))
      || !safeText(candidate.advertiser_name, 160)
      || !safeText(candidate.source_campaign_name, 160)
      || !safeText(candidate.suggested_owner_name, 200)
      || !explicitTimestamp(candidate.completed_at)
      || (candidate.queue_scope !== "personal" && candidate.queue_scope !== "organization")
      || typeof candidate.has_outstanding_receivable !== "boolean"
      || candidate.can_create !== true
      || (role === "salesperson") !== (candidate.queue_scope === "personal")
      || keys.has(candidate.candidate_key as string)) {
      throw new RenewalPipelineQueryError();
    }
    const completedAt = Date.parse(candidate.completed_at);
    if (completedAt < previousTimestamp) throw new RenewalPipelineQueryError();
    previousTimestamp = completedAt;
    const candidateKey = candidate.candidate_key as string;
    keys.add(candidateKey);
    return {
      candidateKey,
      advertiserName: candidate.advertiser_name,
      sourceCampaignName: candidate.source_campaign_name,
      completedAt: new Date(candidate.completed_at).toISOString(),
      suggestedOwnerName: candidate.suggested_owner_name,
      queueScope: candidate.queue_scope,
      hasOutstandingReceivable: candidate.has_outstanding_receivable,
    };
  });
}

function validateActiveOpportunities(
  value: unknown,
  limit: number,
  role: InternalRole,
): ActiveRenewalOpportunity[] {
  if (!Array.isArray(value) || value.length > limit) throw new RenewalPipelineQueryError();
  if ((role === "finance" || role === "designer") && value.length !== 0) {
    throw new RenewalPipelineQueryError();
  }
  const keys = new Set<string>();
  let previousDate = "";

  return value.map((candidate) => {
    if (!exactDataRecord(candidate, OPPORTUNITY_KEYS)
      || !OPPORTUNITY_KEY.test(String(candidate.opportunity_key))
      || !safeText(candidate.advertiser_name, 160)
      || !safeText(candidate.source_campaign_name, 160)
      || !safeText(candidate.assigned_owner_name, 200)
      || !ACTIVE_STAGES.has(candidate.stage as ActiveRenewalOpportunity["stage"])
      || !canonicalDate(candidate.next_follow_up_on)
      || !(candidate.campaign_key === null || (
        candidate.stage === "reserved" && CAMPAIGN_KEY.test(String(candidate.campaign_key))
      ))
      || (candidate.stage === "reserved") !== (candidate.campaign_key !== null)
      || keys.has(candidate.opportunity_key as string)
      || (previousDate !== "" && candidate.next_follow_up_on < previousDate)) {
      throw new RenewalPipelineQueryError();
    }
    previousDate = candidate.next_follow_up_on;
    const opportunityKey = candidate.opportunity_key as string;
    keys.add(opportunityKey);
    return {
      opportunityKey,
      advertiserName: candidate.advertiser_name,
      sourceCampaignName: candidate.source_campaign_name,
      stage: candidate.stage as ActiveRenewalOpportunity["stage"],
      nextFollowUpOn: candidate.next_follow_up_on,
      assignedOwnerName: candidate.assigned_owner_name,
      campaignKey: candidate.campaign_key as string | null,
    };
  });
}

export async function loadRenewalPipeline(limit = 100): Promise<RenewalPipeline> {
  if (!Number.isInteger(limit) || limit < 1 || limit > 200) {
    throw new RenewalPipelineQueryError();
  }
  const { getCurrentContext } = await import("@/lib/auth");
  const context = await getCurrentContext();
  const role = context.membership?.role;
  if (!INTERNAL_ROLES.has(role as InternalRole)) throw new RenewalPipelineQueryError();

  const client = context.supabase as unknown as {
    rpc: (
      name: string,
      parameters: Record<string, unknown>,
    ) => Promise<{ data: unknown; error: unknown }>;
  };
  const [candidateResult, opportunityResult] = await Promise.all([
    client.rpc("get_campaign_renewal_candidates", {
      p_org_id: context.organizationId,
      p_limit: limit,
    }),
    client.rpc("get_active_renewal_opportunities", {
      p_org_id: context.organizationId,
      p_limit: limit,
    }),
  ]);
  if (candidateResult.error || opportunityResult.error) {
    throw new RenewalPipelineQueryError();
  }
  return {
    candidates: validateCandidates(candidateResult.data, limit, role as InternalRole),
    activeOpportunities: validateActiveOpportunities(
      opportunityResult.data,
      limit,
      role as InternalRole,
    ),
  };
}

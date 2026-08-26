import "server-only";

import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError } from "@/lib/query";
import {
  hasExactOwnDataKeys,
  isCanonicalIsoTimestamp,
  isCanonicalUuid,
} from "@/lib/validation";

export type ClientSalesServiceOnboardingStatus =
  | "decision_required"
  | "no_onboarding"
  | "service_handoff_required"
  | "playbook_handoff_completed"
  | "existing_service_linked";

export type ClientSalesServiceLineageService = {
  serviceName: string;
  onboardingStatus: Exclude<
    ClientSalesServiceOnboardingStatus,
    "decision_required" | "no_onboarding"
  >;
  clientServiceStatus: "active" | "paused" | "ended" | null;
  playbookName: string | null;
  playbookVersion: number | null;
  firstDueOn: string | null;
  currentObligationState: "no_obligations" | "active" | "inactive" | null;
};

export type ClientSalesServiceLineageOpportunity = {
  opportunityKey: string;
  opportunityTitle: string;
  ownerName: string | null;
  wonAt: string;
  decisionOutcome: "no_onboarding" | "services_confirmed" | null;
  decisionRecordedAt: string | null;
  onboardingStatus: "decision_required" | "no_onboarding" | null;
  services: ClientSalesServiceLineageService[];
};

export type ClientSalesServiceLineageSnapshot = {
  opportunities: ClientSalesServiceLineageOpportunity[];
  evaluatedRowCount: number;
  isTruncated: boolean;
  evaluationComplete: boolean;
};

type RpcClient = {
  rpc: (name: string, args: Record<string, unknown>) => PromiseLike<{
    data: unknown;
    error: unknown;
  }>;
};

const ROW_KEYS = [
  "opportunity_key", "opportunity_title", "sales_owner_name", "won_at",
  "decision_outcome", "decision_recorded_at", "service_code", "service_name",
  "onboarding_status", "resolution_key", "client_service_status",
  "playbook_name", "playbook_version", "first_due_on",
  "current_obligation_state", "evaluated_count", "is_truncated",
  "evaluation_complete",
] as const;
const OPAQUE_KEY = /^msp1_[0-9a-f]{64}$/u;
const SERVICE_CODE = /^[a-z][a-z0-9_]{0,39}$/u;
const ISO_DATE = /^\d{4}-\d{2}-\d{2}$/u;
const UNSAFE_TEXT = /[<>\p{Cc}\p{Cf}]/u;
const UUID_TEXT = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/iu;
const INTERNAL_TEXT = /(?:msp1_|org1_|[0-9a-f]{64}|organization_id|membership_id|relationship_id|assignment_id|operation_id|sqlstate|storage\/)/iu;
const SECRET_TEXT = /(?:password|passwd|api[ _-]?key|access[ _-]?token|secret|bearer)\s*[:=]|(?:^|[^A-Za-z0-9])(?:sk|pk|rk)_[A-Za-z0-9_-]{16,}/iu;
const OUTCOMES = new Set(["no_onboarding", "services_confirmed"]);
const STATUSES = new Set<ClientSalesServiceOnboardingStatus>([
  "decision_required", "no_onboarding", "service_handoff_required",
  "playbook_handoff_completed", "existing_service_linked",
]);
const SERVICE_STATUSES = new Set(["active", "paused", "ended"]);
const OBLIGATION_STATES = new Set(["no_obligations", "active", "inactive"]);

export class ClientSalesServiceLineageQueryError extends ApplicationQueryError {
  constructor() {
    super("Client sales-to-Service lineage");
    this.message = "Client sales-to-Service lineage could not be loaded.";
    this.name = "ClientSalesServiceLineageQueryError";
  }
}

function fail(): never {
  throw new ClientSalesServiceLineageQueryError();
}

function safeText(value: unknown, maximum: number): value is string {
  return typeof value === "string"
    && value === value.normalize("NFKC").trim()
    && [...value].length >= 1 && [...value].length <= maximum
    && !UNSAFE_TEXT.test(value) && !UUID_TEXT.test(value)
    && !INTERNAL_TEXT.test(value) && !SECRET_TEXT.test(value);
}

function validDate(value: unknown): value is string {
  if (typeof value !== "string" || !ISO_DATE.test(value)) return false;
  const date = new Date(`${value}T00:00:00Z`);
  return Number.isFinite(date.valueOf()) && date.toISOString().slice(0, 10) === value;
}

function validMetadata(row: Record<string, unknown>): boolean {
  return Number.isSafeInteger(row.evaluated_count)
    && Number(row.evaluated_count) >= 0
    && typeof row.is_truncated === "boolean"
    && typeof row.evaluation_complete === "boolean"
    && row.is_truncated !== row.evaluation_complete;
}

type ParsedRow = {
  opportunityKey: string;
  opportunityTitle: string;
  ownerName: string | null;
  wonAt: string;
  decisionOutcome: ClientSalesServiceLineageOpportunity["decisionOutcome"];
  decisionRecordedAt: string | null;
  serviceCode: string | null;
  service: ClientSalesServiceLineageService | null;
  onboardingStatus: ClientSalesServiceOnboardingStatus;
  evaluatedCount: number;
  isTruncated: boolean;
  evaluationComplete: boolean;
};

function parseRow(value: unknown): ParsedRow {
  if (!hasExactOwnDataKeys(value, ROW_KEYS)) fail();
  const row = value as Record<string, unknown>;
  const status = row.onboarding_status as ClientSalesServiceOnboardingStatus;
  if (typeof row.opportunity_key !== "string" || !OPAQUE_KEY.test(row.opportunity_key)
    || !safeText(row.opportunity_title, 160)
    || !(row.sales_owner_name === null || safeText(row.sales_owner_name, 160))
    || !isCanonicalIsoTimestamp(row.won_at)
    || !(row.decision_outcome === null
      || typeof row.decision_outcome === "string" && OUTCOMES.has(row.decision_outcome))
    || !(row.decision_recorded_at === null
      || isCanonicalIsoTimestamp(row.decision_recorded_at))
    || !(typeof row.onboarding_status === "string" && STATUSES.has(status))
    || !validMetadata(row)) fail();

  const decisionOnly = status === "decision_required" || status === "no_onboarding";
  if (decisionOnly) {
    if (row.service_code !== null || row.service_name !== null
      || row.resolution_key !== null || row.client_service_status !== null
      || row.playbook_name !== null || row.playbook_version !== null
      || row.first_due_on !== null || row.current_obligation_state !== null
      || (status === "decision_required"
        && (row.decision_outcome !== null || row.decision_recorded_at !== null))
      || (status === "no_onboarding"
        && (row.decision_outcome !== "no_onboarding"
          || row.decision_recorded_at === null))) fail();
    return {
      opportunityKey: row.opportunity_key,
      opportunityTitle: row.opportunity_title,
      ownerName: row.sales_owner_name as string | null,
      wonAt: row.won_at as string,
      decisionOutcome: row.decision_outcome as ParsedRow["decisionOutcome"],
      decisionRecordedAt: row.decision_recorded_at as string | null,
      serviceCode: null,
      service: null,
      onboardingStatus: status,
      evaluatedCount: row.evaluated_count as number,
      isTruncated: row.is_truncated as boolean,
      evaluationComplete: row.evaluation_complete as boolean,
    };
  }

  const resolved = status !== "service_handoff_required";
  const playbookHandoff = status === "playbook_handoff_completed";
  if (row.decision_outcome !== "services_confirmed"
    || row.decision_recorded_at === null
    || typeof row.service_code !== "string" || !SERVICE_CODE.test(row.service_code)
    || !safeText(row.service_name, 160)
    || (resolved !== (typeof row.resolution_key === "string"
      && OPAQUE_KEY.test(row.resolution_key)))
    || !(row.client_service_status === null
      || typeof row.client_service_status === "string"
        && SERVICE_STATUSES.has(row.client_service_status))
    || resolved !== (row.client_service_status !== null)
    || !(row.playbook_name === null || safeText(row.playbook_name, 160))
    || !(row.playbook_version === null
      || Number.isSafeInteger(row.playbook_version) && Number(row.playbook_version) >= 1)
    || playbookHandoff !== (row.playbook_name !== null)
    || playbookHandoff !== (row.playbook_version !== null)
    || !(row.first_due_on === null || validDate(row.first_due_on))
    || !(row.current_obligation_state === null
      || typeof row.current_obligation_state === "string"
        && OBLIGATION_STATES.has(row.current_obligation_state))
    || resolved !== (row.current_obligation_state !== null)
    || playbookHandoff && row.first_due_on === null) fail();

  return {
    opportunityKey: row.opportunity_key,
    opportunityTitle: row.opportunity_title,
    ownerName: row.sales_owner_name as string | null,
    wonAt: row.won_at as string,
    decisionOutcome: "services_confirmed",
    decisionRecordedAt: row.decision_recorded_at as string,
    serviceCode: row.service_code,
    service: {
      serviceName: row.service_name,
      onboardingStatus: status,
      clientServiceStatus: row.client_service_status as ClientSalesServiceLineageService["clientServiceStatus"],
      playbookName: row.playbook_name as string | null,
      playbookVersion: row.playbook_version as number | null,
      firstDueOn: row.first_due_on as string | null,
      currentObligationState: row.current_obligation_state as ClientSalesServiceLineageService["currentObligationState"],
    },
    onboardingStatus: status,
    evaluatedCount: row.evaluated_count as number,
    isTruncated: row.is_truncated as boolean,
    evaluationComplete: row.evaluation_complete as boolean,
  };
}

export async function loadClientSalesServiceLineage(
  clientReference: string,
  limit = 100,
): Promise<ClientSalesServiceLineageSnapshot> {
  if ((!isCanonicalUuid(clientReference) && !OPAQUE_KEY.test(clientReference))
    || !Number.isSafeInteger(limit) || limit < 1 || limit > 200) fail();
  let result;
  try {
    const { organizationId, supabase } = await getCurrentContext();
    result = await (supabase as unknown as RpcClient).rpc(
      "get_client_sales_service_lineage_v2",
      { p_org_id: organizationId, p_client_key: clientReference, p_limit: limit },
    );
  } catch {
    return fail();
  }
  if (result.error || !Array.isArray(result.data) || result.data.length > limit) fail();
  if (result.data.length === 0) {
    return { opportunities: [], evaluatedRowCount: 0, isTruncated: false, evaluationComplete: true };
  }

  const parsed = result.data.map(parseRow);
  const first = parsed[0];
  if (parsed.some((row) => row.evaluatedCount !== first.evaluatedCount
    || row.isTruncated !== first.isTruncated
    || row.evaluationComplete !== first.evaluationComplete)
    || first.evaluatedCount < parsed.length) fail();

  const grouped = new Map<string, ClientSalesServiceLineageOpportunity>();
  const serviceCodes = new Map<string, Set<string>>();
  for (const row of parsed) {
    const existing = grouped.get(row.opportunityKey);
    if (existing && (existing.opportunityTitle !== row.opportunityTitle
      || existing.ownerName !== row.ownerName || existing.wonAt !== row.wonAt
      || existing.decisionOutcome !== row.decisionOutcome
      || existing.decisionRecordedAt !== row.decisionRecordedAt
      || existing.onboardingStatus !== null)) fail();
    const opportunity: ClientSalesServiceLineageOpportunity = existing ?? {
      opportunityKey: row.opportunityKey,
      opportunityTitle: row.opportunityTitle,
      ownerName: row.ownerName,
      wonAt: row.wonAt,
      decisionOutcome: row.decisionOutcome,
      decisionRecordedAt: row.decisionRecordedAt,
      onboardingStatus: row.service
        ? null
        : row.onboardingStatus as "decision_required" | "no_onboarding",
      services: [],
    };
    if (!existing) {
      grouped.set(row.opportunityKey, opportunity);
      serviceCodes.set(row.opportunityKey, new Set());
    }
    if (row.service && row.serviceCode) {
      const codes = serviceCodes.get(row.opportunityKey)!;
      if (codes.has(row.serviceCode)) fail();
      codes.add(row.serviceCode);
      opportunity.services.push(row.service);
    } else if (existing || opportunity.services.length > 0) fail();
  }
  return {
    opportunities: [...grouped.values()],
    evaluatedRowCount: first.evaluatedCount,
    isTruncated: first.isTruncated,
    evaluationComplete: first.evaluationComplete,
  };
}

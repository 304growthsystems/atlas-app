import "server-only";

import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError } from "@/lib/query";
import {
  hasExactOwnDataKeys,
  isCanonicalIsoTimestamp,
} from "@/lib/validation";

export type WonSaleOnboardingOutcome = "no_onboarding" | "services_confirmed";

export type WonSaleOnboardingService = {
  serviceKey: string;
  serviceCode: string;
  serviceName: string;
  wasSuggested: boolean;
  isConfirmedSold: boolean;
  handoffCompleted: boolean;
};

export type WonSaleOnboardingStatus = {
  opportunityKey: string;
  opportunityTitle: string;
  clientName: string;
  wonVersion: number;
  decisionKey: string | null;
  decisionOutcome: WonSaleOnboardingOutcome | null;
  decisionRecordedAt: string | null;
  services: WonSaleOnboardingService[];
  handoffCount: number;
  evaluationComplete: boolean;
};

export type WonSaleHandoffOwner = {
  ownerKey: string;
  displayName: string;
  role: "owner" | "administrator";
};

export type WonSaleHandoffOption = {
  serviceCode: string;
  serviceName: string;
  playbookKey: string | null;
  playbookVersion: number | null;
  playbookRevision: number | null;
  playbookName: string | null;
  eligibleOwners: WonSaleHandoffOwner[];
  blockerCode: "handoff_complete" | "service_already_current" | "active_playbook_required" | null;
};

export type WonSaleExistingServiceLinkOption = {
  serviceCode: string;
  serviceName: string;
  clientServiceKey: string;
  clientServiceStatus: "active";
  primaryOwnerName: string;
  startedOn: string;
  blockerCode: "service_already_resolved" | null;
};

export type WonSaleOnboardingDecisionResult = {
  opportunityKey: string;
  outcome: WonSaleOnboardingOutcome;
  soldServiceCount: number;
  replayed: boolean;
};

export type WonSaleServiceHandoffResult = {
  opportunityKey: string;
  serviceCode: string;
  clientServiceStatus: "active";
  obligationCount: number;
  requestCount: number;
  replayed: boolean;
};

export type WonSaleExistingServiceLinkResult = {
  opportunityKey: string;
  serviceCode: string;
  clientServiceStatus: "active";
  replayed: boolean;
};

export type WonSaleOnboardingFailure =
  | "WON_SALE_ONBOARDING_INVALID_INPUT"
  | "WON_SALE_ONBOARDING_OPERATION_CONFLICT"
  | "WON_SALE_ONBOARDING_STALE_VERSION"
  | "WON_SALE_PLAYBOOK_STALE_VERSION"
  | "WON_SALE_ONBOARDING_REQUIRES_WON"
  | "WON_SALE_ONBOARDING_ALREADY_DECIDED"
  | "WON_SALE_ONBOARDING_DECISION_REQUIRED"
  | "WON_SALE_SERVICE_HANDOFF_ALREADY_COMPLETE"
  | "WON_SALE_SERVICE_ALREADY_RESOLVED"
  | "SERVICE_PLAYBOOK_ALREADY_APPLIED"
  | "SERVICE_PLAYBOOK_FIRST_DUE_INVALID"
  | "NOT_AUTHORIZED"
  | "WON_SALE_ONBOARDING_COMMAND_FAILED";

type RpcClient = {
  rpc: (name: string, args: Record<string, unknown>) => PromiseLike<{
    data: unknown;
    error: unknown;
  }>;
};

const OPAQUE_KEY = /^msp1_[0-9a-f]{64}$/u;
const SERVICE_CODE = /^[a-z][a-z0-9_]{0,39}$/u;
const UNSAFE_TEXT = /[<>\p{Cc}\p{Cf}]/u;
const UUID_TEXT = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/iu;
const INTERNAL_TEXT = /(?:msp1_|org1_|[0-9a-f]{64}|organization_id|membership_id|relationship_id|assignment_id|operation_id|sqlstate|storage\/)/iu;
const SECRET_TEXT = /(?:password|passwd|api[ _-]?key|access[ _-]?token|secret|bearer)\s*[:=]|(?:^|\D)\d[\d -]{11,23}\d(?:\D|$)|(?:^|[^A-Za-z0-9])(?:sk|pk|rk)_[A-Za-z0-9_-]{16,}|eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}/iu;
const OUTCOMES = new Set(["no_onboarding", "services_confirmed"]);
const BLOCKERS = new Set([
  "handoff_complete", "service_already_current", "active_playbook_required",
]);
const STATUS_KEYS = [
  "opportunity_key", "opportunity_title", "client_name", "won_version",
  "decision_key", "decision_outcome", "decision_recorded_at", "service_options",
  "handoff_count", "evaluation_complete",
] as const;
const SERVICE_KEYS = [
  "service_key", "service_code", "service_name", "was_suggested",
  "is_confirmed_sold", "handoff_completed",
] as const;
const HANDOFF_OPTION_KEYS = [
  "service_code", "service_name", "playbook_key", "playbook_version",
  "playbook_revision", "playbook_name", "eligible_owners", "blocker_code",
] as const;
const EXISTING_SERVICE_OPTION_KEYS = [
  "service_code", "service_name", "client_service_key",
  "client_service_status", "primary_owner_name", "started_on", "blocker_code",
] as const;
const OWNER_KEYS = ["owner_key", "display_name", "role"] as const;
const DECISION_RESULT_KEYS = [
  "opportunity_key", "decision_key", "outcome", "sold_service_count", "replayed",
] as const;
const HANDOFF_RESULT_KEYS = [
  "opportunity_key", "service_code", "handoff_key", "client_service_status",
  "obligation_count", "request_count", "replayed",
] as const;
const EXISTING_SERVICE_RESULT_KEYS = [
  "opportunity_key", "service_code", "resolution_key", "client_service_status", "replayed",
] as const;

export class WonSaleOnboardingQueryError extends ApplicationQueryError {
  constructor() {
    super("Won-Sale Service onboarding");
    this.message = "Won-Sale Service onboarding could not be loaded.";
    this.name = "WonSaleOnboardingQueryError";
  }
}

function fail(): never {
  throw new WonSaleOnboardingQueryError();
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

function integer(value: unknown, minimum = 0): value is number {
  return typeof value === "number" && Number.isSafeInteger(value) && value >= minimum;
}

function opaque(value: unknown): value is string {
  return typeof value === "string" && OPAQUE_KEY.test(value);
}

function canonicalDate(value: unknown): value is string {
  if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}$/u.test(value)) return false;
  const date = new Date(`${value}T00:00:00.000Z`);
  return Number.isFinite(date.valueOf()) && date.toISOString().slice(0, 10) === value;
}

function parseService(value: unknown): WonSaleOnboardingService {
  if (!exact(value, SERVICE_KEYS)
    || !opaque(value.service_key)
    || typeof value.service_code !== "string" || !SERVICE_CODE.test(value.service_code)
    || !safeText(value.service_name, 160)
    || typeof value.was_suggested !== "boolean"
    || typeof value.is_confirmed_sold !== "boolean"
    || typeof value.handoff_completed !== "boolean"
    || value.handoff_completed && !value.is_confirmed_sold) fail();
  return {
    serviceKey: value.service_key,
    serviceCode: value.service_code,
    serviceName: value.service_name,
    wasSuggested: value.was_suggested,
    isConfirmedSold: value.is_confirmed_sold,
    handoffCompleted: value.handoff_completed,
  };
}

export async function loadWonSaleOnboardingStatus(
  opportunityKey: string,
): Promise<WonSaleOnboardingStatus> {
  if (!OPAQUE_KEY.test(opportunityKey)) fail();
  const { organizationId, supabase } = await getCurrentContext();
  const result = await (supabase as unknown as RpcClient).rpc(
    "get_won_sale_onboarding_status",
    { p_org_id: organizationId, p_opportunity_key: opportunityKey },
  );
  if (result.error || !Array.isArray(result.data) || result.data.length !== 1
    || !exact(result.data[0], STATUS_KEYS)) fail();
  const row = result.data[0];
  const hasDecision = row.decision_key !== null;
  if (row.opportunity_key !== opportunityKey
    || !safeText(row.opportunity_title, 160)
    || !safeText(row.client_name, 160)
    || !integer(row.won_version, 1)
    || !(row.decision_key === null || opaque(row.decision_key))
    || !(row.decision_outcome === null
      || typeof row.decision_outcome === "string" && OUTCOMES.has(row.decision_outcome))
    || !(row.decision_recorded_at === null
      || isCanonicalIsoTimestamp(row.decision_recorded_at))
    || hasDecision !== (row.decision_outcome !== null)
    || hasDecision !== (row.decision_recorded_at !== null)
    || !Array.isArray(row.service_options) || row.service_options.length > 200
    || !integer(row.handoff_count)
    || typeof row.evaluation_complete !== "boolean") fail();
  const services = row.service_options.map(parseService);
  if (new Set(services.map((service) => service.serviceKey)).size !== services.length
    || new Set(services.map((service) => service.serviceCode)).size !== services.length
    || row.handoff_count < services.filter((service) => service.handoffCompleted).length
    || !hasDecision && services.some((service) => service.isConfirmedSold)
    || row.decision_outcome === "no_onboarding"
      && services.some((service) => service.isConfirmedSold)) fail();
  return {
    opportunityKey: row.opportunity_key,
    opportunityTitle: row.opportunity_title,
    clientName: row.client_name,
    wonVersion: row.won_version,
    decisionKey: row.decision_key,
    decisionOutcome: row.decision_outcome as WonSaleOnboardingOutcome | null,
    decisionRecordedAt: row.decision_recorded_at,
    services,
    handoffCount: row.handoff_count,
    evaluationComplete: row.evaluation_complete,
  };
}

function parseOwners(value: unknown): WonSaleHandoffOwner[] {
  if (!Array.isArray(value) || value.length > 200) fail();
  const owners = value.map((owner) => {
    if (!exact(owner, OWNER_KEYS) || !opaque(owner.owner_key)
      || !safeText(owner.display_name, 160)
      || !["owner", "administrator"].includes(String(owner.role))) fail();
    return {
      ownerKey: owner.owner_key,
      displayName: owner.display_name,
      role: owner.role as WonSaleHandoffOwner["role"],
    };
  });
  if (new Set(owners.map((owner) => owner.ownerKey)).size !== owners.length) fail();
  return owners;
}

export async function loadWonSaleHandoffOption(
  opportunityKey: string,
  serviceKey: string,
): Promise<WonSaleHandoffOption> {
  if (!OPAQUE_KEY.test(opportunityKey) || !OPAQUE_KEY.test(serviceKey)) fail();
  const { organizationId, supabase } = await getCurrentContext();
  const result = await (supabase as unknown as RpcClient).rpc(
    "get_won_sale_service_handoff_options",
    {
      p_org_id: organizationId,
      p_opportunity_key: opportunityKey,
      p_service_key: serviceKey,
      p_limit: 200,
    },
  );
  if (result.error || !Array.isArray(result.data) || result.data.length !== 1
    || !exact(result.data[0], HANDOFF_OPTION_KEYS)) fail();
  const row = result.data[0];
  const hasPlaybook = row.playbook_key !== null;
  if (typeof row.service_code !== "string" || !SERVICE_CODE.test(row.service_code)
    || !safeText(row.service_name, 160)
    || !(row.playbook_key === null || opaque(row.playbook_key))
    || !(row.playbook_version === null || integer(row.playbook_version, 1))
    || !(row.playbook_revision === null || integer(row.playbook_revision, 1))
    || !(row.playbook_name === null || safeText(row.playbook_name, 160))
    || !(row.blocker_code === null
      || typeof row.blocker_code === "string" && BLOCKERS.has(row.blocker_code))
    || hasPlaybook !== (row.playbook_version !== null)
    || hasPlaybook !== (row.playbook_revision !== null)
    || hasPlaybook !== (row.playbook_name !== null)
    || !hasPlaybook && row.blocker_code !== "active_playbook_required") fail();
  return {
    serviceCode: row.service_code,
    serviceName: row.service_name,
    playbookKey: row.playbook_key,
    playbookVersion: row.playbook_version,
    playbookRevision: row.playbook_revision,
    playbookName: row.playbook_name,
    eligibleOwners: parseOwners(row.eligible_owners),
    blockerCode: row.blocker_code as WonSaleHandoffOption["blockerCode"],
  };
}

export async function loadWonSaleExistingServiceLinkOption(
  opportunityKey: string,
  serviceKey: string,
): Promise<WonSaleExistingServiceLinkOption> {
  if (!OPAQUE_KEY.test(opportunityKey) || !OPAQUE_KEY.test(serviceKey)) fail();
  const { organizationId, supabase } = await getCurrentContext();
  const result = await (supabase as unknown as RpcClient).rpc(
    "get_won_sale_existing_service_link_option",
    {
      p_org_id: organizationId,
      p_opportunity_key: opportunityKey,
      p_service_key: serviceKey,
    },
  );
  if (result.error || !Array.isArray(result.data) || result.data.length !== 1
    || !exact(result.data[0], EXISTING_SERVICE_OPTION_KEYS)) fail();
  const row = result.data[0];
  if (typeof row.service_code !== "string" || !SERVICE_CODE.test(row.service_code)
    || !safeText(row.service_name, 160)
    || !opaque(row.client_service_key)
    || row.client_service_status !== "active"
    || !safeText(row.primary_owner_name, 160)
    || !canonicalDate(row.started_on)
    || !(row.blocker_code === null || row.blocker_code === "service_already_resolved")) fail();
  return {
    serviceCode: row.service_code,
    serviceName: row.service_name,
    clientServiceKey: row.client_service_key,
    clientServiceStatus: "active",
    primaryOwnerName: row.primary_owner_name,
    startedOn: row.started_on,
    blockerCode: row.blocker_code,
  };
}

async function execute(name: string, args: Record<string, unknown>): Promise<Record<string, unknown>> {
  const { organizationId, supabase } = await getCurrentContext();
  const result = await (supabase as unknown as RpcClient).rpc(name, {
    p_org_id: organizationId,
    ...args,
  });
  if (result.error) throw result.error;
  if (!Array.isArray(result.data) || result.data.length !== 1) fail();
  return result.data[0] as Record<string, unknown>;
}

export async function executeWonSaleOnboardingDecision(
  args: Record<string, unknown>,
): Promise<WonSaleOnboardingDecisionResult> {
  const row = await execute("record_won_sale_onboarding_decision", args);
  if (!exact(row, DECISION_RESULT_KEYS)
    || !opaque(row.opportunity_key) || !opaque(row.decision_key)
    || typeof row.outcome !== "string" || !OUTCOMES.has(row.outcome)
    || !integer(row.sold_service_count)
    || typeof row.replayed !== "boolean") fail();
  return {
    opportunityKey: row.opportunity_key,
    outcome: row.outcome as WonSaleOnboardingOutcome,
    soldServiceCount: row.sold_service_count,
    replayed: row.replayed,
  };
}

export async function executeWonSaleServiceHandoff(
  args: Record<string, unknown>,
): Promise<WonSaleServiceHandoffResult> {
  const row = await execute("complete_won_sale_service_handoff", args);
  if (!exact(row, HANDOFF_RESULT_KEYS)
    || !opaque(row.opportunity_key) || !opaque(row.handoff_key)
    || typeof row.service_code !== "string" || !SERVICE_CODE.test(row.service_code)
    || row.client_service_status !== "active"
    || !integer(row.obligation_count) || !integer(row.request_count)
    || typeof row.replayed !== "boolean") fail();
  return {
    opportunityKey: row.opportunity_key,
    serviceCode: row.service_code,
    clientServiceStatus: "active",
    obligationCount: row.obligation_count,
    requestCount: row.request_count,
    replayed: row.replayed,
  };
}

export async function executeWonSaleExistingServiceLink(
  args: Record<string, unknown>,
): Promise<WonSaleExistingServiceLinkResult> {
  const row = await execute("link_won_sale_to_existing_client_service", args);
  if (!exact(row, EXISTING_SERVICE_RESULT_KEYS)
    || !opaque(row.opportunity_key) || !opaque(row.resolution_key)
    || typeof row.service_code !== "string" || !SERVICE_CODE.test(row.service_code)
    || row.client_service_status !== "active"
    || typeof row.replayed !== "boolean") fail();
  return {
    opportunityKey: row.opportunity_key,
    serviceCode: row.service_code,
    clientServiceStatus: "active",
    replayed: row.replayed,
  };
}

export function wonSaleOnboardingFailure(error: unknown): WonSaleOnboardingFailure {
  const message = typeof error === "object" && error !== null && "message" in error
    ? String(error.message) : "";
  for (const token of [
    "WON_SALE_ONBOARDING_OPERATION_CONFLICT",
    "WON_SALE_SERVICE_ALREADY_RESOLVED",
    "WON_SALE_SERVICE_HANDOFF_ALREADY_COMPLETE",
    "WON_SALE_ONBOARDING_DECISION_REQUIRED",
    "WON_SALE_ONBOARDING_ALREADY_DECIDED",
    "WON_SALE_ONBOARDING_STALE_VERSION",
    "WON_SALE_PLAYBOOK_STALE_VERSION",
    "WON_SALE_ONBOARDING_REQUIRES_WON",
    "WON_SALE_ONBOARDING_INVALID_INPUT",
    "SERVICE_PLAYBOOK_ALREADY_APPLIED",
    "SERVICE_PLAYBOOK_FIRST_DUE_INVALID",
    "NOT_AUTHORIZED",
  ] as const) {
    if (message.includes(token)) return token;
  }
  return "WON_SALE_ONBOARDING_COMMAND_FAILED";
}

import "server-only";

import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError, requireQueryArrayData } from "@/lib/query";
import { hasExactOwnDataKeys } from "@/lib/validation";

const ROW_KEYS = [
  "section_code", "reason_code", "client_name", "service_name",
  "headline_text", "detail_text", "relevant_on", "operator_summary_text",
  "operator_priorities_text", "destination_kind", "destination_key",
  "organization_timezone",
  "evaluated_source_count", "is_truncated", "evaluation_complete",
  "sales_evaluation_state", "onboarding_evaluation_state",
  "request_evaluation_state", "delivery_evaluation_state",
  "report_evaluation_state",
] as const;
const SECTIONS = [
  "needs_attention", "provider_work", "new_business", "new_services",
  "recently_completed", "latest_report",
] as const;
const REASONS = [
  "client_request_waiting", "scheduled_service", "response_under_review",
  "new_lead_received", "lead_follow_up", "open_opportunity", "won_opportunity",
  "lost_opportunity", "onboarding_awaiting_setup", "service_setup",
  "service_activated",
  "service_completed", "request_completed", "finalized_service_report",
] as const;
const EVALUATION_STATES = [
  "complete", "incomplete", "non_applicable", "truncated", "unavailable",
] as const;
const REASON_SECTION: Record<typeof REASONS[number], typeof SECTIONS[number]> = {
  client_request_waiting: "needs_attention",
  scheduled_service: "provider_work",
  response_under_review: "provider_work",
  new_lead_received: "new_business",
  lead_follow_up: "new_business",
  open_opportunity: "new_business",
  won_opportunity: "new_business",
  lost_opportunity: "new_business",
  onboarding_awaiting_setup: "new_services",
  service_setup: "new_services",
  service_activated: "new_services",
  service_completed: "recently_completed",
  request_completed: "recently_completed",
  finalized_service_report: "latest_report",
};
const OPAQUE_KEY = /^msp1_[0-9a-f]{64}$/u;
const UNSAFE_TEXT = /[<>\u0000-\u001f\u007f-\u009f]|\p{Cf}/u;
const UUID_TEXT = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/iu;
const INTERNAL_TEXT = /(?:msp1_|org1_|[0-9a-f]{64}|organization_id|membership_id|relationship_id|assignment_id|operation_id|storage\/|direct mail|task)/iu;
const SECRET_TEXT = /(?:password|passwd|api[ _-]?key|access[ _-]?token|secret|bearer)\s*[:=]/iu;
const DATE = /^(\d{4})-(\d{2})-(\d{2})$/;

export type ClientHomeSection = typeof SECTIONS[number];
export type ClientHomeReason = typeof REASONS[number];
export type ClientHomeEvaluationState = typeof EVALUATION_STATES[number];
export type ClientHomeDestination = {
  kind: "client_request" | "service_report";
  key: string;
};
export type ClientHomeItem = {
  section: ClientHomeSection;
  reason: ClientHomeReason;
  clientName: string;
  serviceName: string | null;
  headline: string;
  detail: string;
  relevantOn: string | null;
  operatorSummary: string | null;
  operatorPriorities: string | null;
  destination: ClientHomeDestination | null;
};
export type ClientHomeEvaluation = {
  organizationTimezone: string | null;
  evaluatedSourceCount: number;
  isTruncated: boolean;
  evaluationComplete: boolean;
  salesState: ClientHomeEvaluationState;
  onboardingState: ClientHomeEvaluationState;
  requestState: ClientHomeEvaluationState;
  deliveryState: ClientHomeEvaluationState;
  reportState: ClientHomeEvaluationState;
};

const evaluations = new WeakMap<ClientHomeItem[], ClientHomeEvaluation>();

function fail(): never {
  throw new ApplicationQueryError("Client Home");
}

function safeText(value: unknown, maximum: number): value is string {
  return typeof value === "string"
    && value === value.normalize("NFKC").trim()
    && [...value].length >= 1 && [...value].length <= maximum
    && !UNSAFE_TEXT.test(value) && !UUID_TEXT.test(value)
    && !INTERNAL_TEXT.test(value) && !SECRET_TEXT.test(value);
}

function nullableSafeText(value: unknown, maximum: number): value is string | null {
  return value === null || safeText(value, maximum);
}

function canonicalDate(value: unknown): value is string {
  if (typeof value !== "string") return false;
  const match = DATE.exec(value);
  if (!match) return false;
  const [year, month, day] = match.slice(1).map(Number);
  const date = new Date(0);
  date.setUTCFullYear(year, month - 1, day);
  date.setUTCHours(0, 0, 0, 0);
  return year >= 1 && date.getUTCFullYear() === year
    && date.getUTCMonth() === month - 1 && date.getUTCDate() === day;
}

function validTimezone(value: unknown): value is string {
  if (typeof value !== "string" || value.length < 1 || value.length > 100) return false;
  try {
    new Intl.DateTimeFormat("en-US", { timeZone: value }).format(0);
    return true;
  } catch {
    return false;
  }
}

function evaluationState(value: unknown): value is ClientHomeEvaluationState {
  return typeof value === "string"
    && EVALUATION_STATES.includes(value as ClientHomeEvaluationState);
}

export async function loadClientHome(limit = 40): Promise<ClientHomeItem[]> {
  if (!Number.isInteger(limit) || limit < 1 || limit > 50) fail();
  const context = await getCurrentContext().catch(fail);
  const rows = requireQueryArrayData(
    "Client Home",
    await (context.supabase as unknown as {
      rpc: (name: string, args: Record<string, unknown>) => PromiseLike<{
        data: unknown; error: unknown;
      }>;
    }).rpc("get_client_home", { p_org_id: context.organizationId, p_limit: limit }),
    limit,
  );

  const metadataState: { value: ClientHomeEvaluation | null } = { value: null };
  const items = rows.flatMap((raw) => {
    if (!hasExactOwnDataKeys(raw, ROW_KEYS)) fail();
    const sourceStates = [
      raw.sales_evaluation_state, raw.onboarding_evaluation_state,
      raw.request_evaluation_state, raw.delivery_evaluation_state,
      raw.report_evaluation_state,
    ];
    if (!Number.isInteger(raw.evaluated_source_count)
      || (raw.evaluated_source_count as number) < 0
      || typeof raw.is_truncated !== "boolean"
      || raw.is_truncated !== ((raw.evaluated_source_count as number) > limit)
      || typeof raw.evaluation_complete !== "boolean"
      || !sourceStates.every(evaluationState)
      || raw.evaluation_complete !== (!raw.is_truncated && sourceStates.every(
        (state) => state === "complete" || state === "non_applicable",
      ))
      || raw.request_evaluation_state === "incomplete"
      || raw.request_evaluation_state === "non_applicable"
      || raw.delivery_evaluation_state === "incomplete"
      || raw.report_evaluation_state === "incomplete"
      || raw.report_evaluation_state === "unavailable"
      || raw.organization_timezone === null && (
        raw.request_evaluation_state !== "unavailable"
        || [raw.sales_evaluation_state, raw.onboarding_evaluation_state,
          raw.delivery_evaluation_state].some(
          (state) => state === "complete" || state === "truncated",
        )
      )
      || raw.organization_timezone !== null && sourceStates.slice(0, 4).includes("unavailable")
      || raw.organization_timezone !== null && !validTimezone(raw.organization_timezone)) fail();

    const rowMetadata = {
      organizationTimezone: raw.organization_timezone as string | null,
      evaluatedSourceCount: raw.evaluated_source_count as number,
      isTruncated: raw.is_truncated,
      evaluationComplete: raw.evaluation_complete,
      salesState: raw.sales_evaluation_state as ClientHomeEvaluationState,
      onboardingState: raw.onboarding_evaluation_state as ClientHomeEvaluationState,
      requestState: raw.request_evaluation_state as ClientHomeEvaluationState,
      deliveryState: raw.delivery_evaluation_state as ClientHomeEvaluationState,
      reportState: raw.report_evaluation_state as ClientHomeEvaluationState,
    };
    if (metadataState.value
      && JSON.stringify(metadataState.value) !== JSON.stringify(rowMetadata)) fail();
    metadataState.value = rowMetadata;

    if (raw.section_code === null) {
      if (rows.length !== 1 || raw.evaluated_source_count !== 0
        || ROW_KEYS.slice(1, 11).some((key) => raw[key] !== null)) fail();
      return [];
    }
    if (typeof raw.section_code !== "string" || !SECTIONS.includes(raw.section_code as ClientHomeSection)
      || typeof raw.reason_code !== "string" || !REASONS.includes(raw.reason_code as ClientHomeReason)
      || REASON_SECTION[raw.reason_code as ClientHomeReason] !== raw.section_code
      || !safeText(raw.client_name, 160) || !nullableSafeText(raw.service_name, 160)
      || !safeText(raw.headline_text, 240) || !safeText(raw.detail_text, 300)
      || raw.relevant_on !== null && !canonicalDate(raw.relevant_on)
      || !nullableSafeText(raw.operator_summary_text, 1000)
      || !nullableSafeText(raw.operator_priorities_text, 1000)) fail();
    const report = raw.section_code === "latest_report";
    if (report !== (raw.reason_code === "finalized_service_report")
      || report !== (raw.operator_summary_text !== null)
      || report !== (raw.operator_priorities_text !== null)) fail();
    const requestDestination = [
      "client_request_waiting", "response_under_review",
      "request_completed",
    ].includes(raw.reason_code);
    if (requestDestination
      ? raw.destination_kind !== "client_request"
        || typeof raw.destination_key !== "string" || !OPAQUE_KEY.test(raw.destination_key)
      : report
        ? raw.destination_kind !== "service_report"
          || typeof raw.destination_key !== "string" || !OPAQUE_KEY.test(raw.destination_key)
        : raw.destination_kind !== null || raw.destination_key !== null) fail();
    return [{
      section: raw.section_code as ClientHomeSection,
      reason: raw.reason_code as ClientHomeReason,
      clientName: raw.client_name,
      serviceName: raw.service_name,
      headline: raw.headline_text,
      detail: raw.detail_text,
      relevantOn: raw.relevant_on,
      operatorSummary: raw.operator_summary_text,
      operatorPriorities: raw.operator_priorities_text,
      destination: raw.destination_kind === null ? null : {
        kind: raw.destination_kind as ClientHomeDestination["kind"],
        key: raw.destination_key as string,
      },
    }];
  });
  const evaluation = metadataState.value;
  if (!evaluation || evaluation.evaluatedSourceCount < items.length) fail();
  evaluations.set(items, evaluation);
  return items;
}

export function clientHomeEvaluation(items: ClientHomeItem[]): ClientHomeEvaluation {
  return evaluations.get(items) ?? {
    organizationTimezone: null,
    evaluatedSourceCount: items.length,
    isTruncated: false,
    evaluationComplete: false,
    salesState: "unavailable",
    onboardingState: "unavailable",
    requestState: "unavailable",
    deliveryState: "unavailable",
    reportState: "unavailable",
  };
}

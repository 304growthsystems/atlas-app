import "server-only";

import { ApplicationQueryError } from "@/lib/query";
import { hasExactOwnDataKeys } from "@/lib/validation";

export const SERVICE_OPERATIONAL_ATTENTION_CONDITION_CODES = [
  "service_operational_timezone_invalid",
  "service_occurrence_overdue",
  "service_occurrence_due_today",
] as const;

export const SERVICE_OPERATIONAL_ATTENTION_SEVERITIES = [
  "critical",
  "action_required",
] as const;

export const SERVICE_OPERATIONAL_ATTENTION_ACTION_CODES = [
  "service_configuration_review",
  "service_obligation_review",
] as const;

export type ServiceOperationalAttentionConditionCode =
  (typeof SERVICE_OPERATIONAL_ATTENTION_CONDITION_CODES)[number];
export type ServiceOperationalAttentionSeverity =
  (typeof SERVICE_OPERATIONAL_ATTENTION_SEVERITIES)[number];
export type ServiceOperationalAttentionActionCode =
  (typeof SERVICE_OPERATIONAL_ATTENTION_ACTION_CODES)[number];
export type ServiceOperationalAttentionQueueScope = "organization" | "personal";
export type ServiceOperationalAttentionSubjectType =
  | "organization_configuration"
  | "service_obligation_occurrence";
export type ActiveTaskHandoffStatus = "open" | "in_progress";

export type ServiceOperationalAttentionRawRow = {
  attention_key: string;
  correlation_key: string;
  urgency_window: "immediate";
  condition_code: ServiceOperationalAttentionConditionCode;
  severity: ServiceOperationalAttentionSeverity;
  queue_scope: ServiceOperationalAttentionQueueScope;
  subject_type: ServiceOperationalAttentionSubjectType;
  subject_id: string;
  client_id: string | null;
  client_service_id: string | null;
  service_obligation_id: string | null;
  display_title: string;
  display_detail: string;
  context_label: string | null;
  scheduled_on: string | null;
  days_relative: number | null;
  has_active_task_handoff: boolean;
  active_task_handoff_status: ActiveTaskHandoffStatus | null;
  active_task_handoff_title: string | null;
  active_task_handoff_assignee_display_name: string | null;
  action_code: ServiceOperationalAttentionActionCode;
  can_act: boolean;
};

export type ServiceOperationalAttention = {
  attentionKey: string;
  correlationKey: string;
  urgencyWindow: "immediate";
  conditionCode: ServiceOperationalAttentionConditionCode;
  severity: ServiceOperationalAttentionSeverity;
  queueScope: ServiceOperationalAttentionQueueScope;
  subject: {
    type: ServiceOperationalAttentionSubjectType;
    id: string;
  };
  navigation: {
    clientId: string | null;
    clientServiceId: string | null;
    serviceObligationId: string | null;
  };
  display: {
    title: string;
    detail: string;
    contextLabel?: string | null;
  };
  scheduledOn: string | null;
  daysRelative: number | null;
  activeTaskHandoff: {
    status: ActiveTaskHandoffStatus;
    title: string;
    assigneeDisplayName: string | null;
  } | null;
  actionCode: ServiceOperationalAttentionActionCode;
  canAct: boolean;
};

type ServiceAttentionRole =
  | "owner"
  | "administrator"
  | "sales_manager"
  | "salesperson"
  | "finance"
  | "designer";

const OPERATION = "service operational attention";
const RPC_NAME = "get_command_center_service_attention";
const ROW_KEYS = [
  "attention_key",
  "correlation_key",
  "urgency_window",
  "condition_code",
  "severity",
  "queue_scope",
  "subject_type",
  "subject_id",
  "client_id",
  "client_service_id",
  "service_obligation_id",
  "display_title",
  "display_detail",
  "context_label",
  "scheduled_on",
  "days_relative",
  "has_active_task_handoff",
  "active_task_handoff_status",
  "active_task_handoff_title",
  "active_task_handoff_assignee_display_name",
  "action_code",
  "can_act",
] as const;
const CONDITION_CODES = new Set<string>(
  SERVICE_OPERATIONAL_ATTENTION_CONDITION_CODES,
);
const SEVERITIES = new Set<string>(SERVICE_OPERATIONAL_ATTENTION_SEVERITIES);
const ACTION_CODES = new Set<string>(SERVICE_OPERATIONAL_ATTENTION_ACTION_CODES);
const ROLES = new Set<ServiceAttentionRole>([
  "owner", "administrator", "sales_manager", "salesperson", "finance",
  "designer",
]);
const ACTIVE_TASK_STATUSES = new Set<string>(["open", "in_progress"]);
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const ATTENTION_KEY = /^soa1_[0-9a-f]{64}$/;
const CORRELATION_KEY = /^cc1_[0-9a-f]{64}$/;
const DATE = /^(\d{4})-(\d{2})-(\d{2})$/;
const UNSAFE_TEXT = /[<>\u0000-\u001f\u007f-\u009f]/u;
const UUID_IN_TEXT = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/i;
const INTERNAL_TOKEN = /(?:sqlstate|organization_id|membership_id|profile_id|user_id|operation_id|event_id|evidence_id|task_id)/i;
const URLISH = /(?:https?:\/\/|www\.)/i;

function fail(): never {
  throw new ApplicationQueryError(OPERATION);
}

function isUuid(value: unknown): value is string {
  return typeof value === "string" && UUID.test(value);
}

function isCanonicalDate(value: unknown): value is string {
  if (typeof value !== "string") return false;
  const match = DATE.exec(value);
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

function isCanonicalText(value: unknown, maximum: number): value is string {
  return typeof value === "string"
    && value === value.normalize("NFKC").trim()
    && [...value].length >= 1
    && [...value].length <= maximum
    && !UNSAFE_TEXT.test(value);
}

function isSafeDisplayText(value: unknown, maximum: number): value is string {
  return isCanonicalText(value, maximum)
    && !UUID_IN_TEXT.test(value)
    && !INTERNAL_TOKEN.test(value)
    && !URLISH.test(value);
}

function isSafeAssignee(value: unknown): value is string {
  return isSafeDisplayText(value, 200) && !value.includes("@");
}

function isExactEnumerableDataRow(
  value: unknown,
): value is Record<(typeof ROW_KEYS)[number], unknown> {
  if (!hasExactOwnDataKeys(value, ROW_KEYS)) return false;
  const descriptors = Object.getOwnPropertyDescriptors(value);
  return ROW_KEYS.every((key) => descriptors[key]?.enumerable === true);
}

function isKnown<T extends string>(
  value: unknown,
  values: ReadonlySet<string>,
): value is T {
  return typeof value === "string" && values.has(value);
}

function validHandoffTuple(row: Record<string, unknown>): boolean {
  if (typeof row.has_active_task_handoff !== "boolean") return false;
  if (!row.has_active_task_handoff) {
    return row.active_task_handoff_status === null
      && row.active_task_handoff_title === null
      && row.active_task_handoff_assignee_display_name === null;
  }
  return isKnown<ActiveTaskHandoffStatus>(
    row.active_task_handoff_status,
    ACTIVE_TASK_STATUSES,
  )
    && isCanonicalText(row.active_task_handoff_title, 200)
    && (row.active_task_handoff_assignee_display_name === null
      || isSafeAssignee(row.active_task_handoff_assignee_display_name));
}

function validRoleProjection(
  row: ServiceOperationalAttentionRawRow,
  role: ServiceAttentionRole,
): boolean {
  if (role === "finance" || role === "designer") return false;
  const expectedScope = role === "salesperson" ? "personal" : "organization";
  if (row.queue_scope !== expectedScope) return false;
  if (row.condition_code === "service_operational_timezone_invalid") {
    return (role === "owner" || role === "administrator") && row.can_act;
  }
  const expectedCanAct = role === "owner" || role === "administrator";
  return row.can_act === expectedCanAct;
}

function validConfigurationRow(row: ServiceOperationalAttentionRawRow): boolean {
  return row.condition_code === "service_operational_timezone_invalid"
    && row.severity === "critical"
    && row.queue_scope === "organization"
    && row.subject_type === "organization_configuration"
    && row.client_id === null
    && row.client_service_id === null
    && row.service_obligation_id === null
    && row.display_title === "Service attention timezone needs review"
    && row.display_detail === "Service due dates cannot be evaluated until the organization timezone is corrected."
    && row.scheduled_on === null
    && row.days_relative === null
    && !row.has_active_task_handoff
    && row.action_code === "service_configuration_review"
    && row.can_act;
}

function validOccurrenceRow(row: ServiceOperationalAttentionRawRow): boolean {
  const overdue = row.condition_code === "service_occurrence_overdue";
  const dueToday = row.condition_code === "service_occurrence_due_today";
  return (overdue || dueToday)
    && row.severity === "action_required"
    && row.subject_type === "service_obligation_occurrence"
    && isUuid(row.client_id)
    && isUuid(row.client_service_id)
    && isUuid(row.service_obligation_id)
    && isCanonicalDate(row.scheduled_on)
    && Number.isSafeInteger(row.days_relative)
    && Math.abs(row.days_relative as number) <= 3_652_058
    && (overdue
      ? (row.days_relative as number) < 0
        && row.display_title.endsWith(" is overdue")
      : row.days_relative === 0
        && row.display_title.endsWith(" is due today"))
    && row.action_code === "service_obligation_review";
}

function rowFromDatabase(
  value: unknown,
  role: ServiceAttentionRole,
): ServiceOperationalAttentionRawRow {
  if (!isExactEnumerableDataRow(value)
    || typeof value.attention_key !== "string"
    || !ATTENTION_KEY.test(value.attention_key)
    || typeof value.correlation_key !== "string"
    || !CORRELATION_KEY.test(value.correlation_key)
    || value.urgency_window !== "immediate"
    || !isKnown<ServiceOperationalAttentionConditionCode>(
      value.condition_code,
      CONDITION_CODES,
    )
    || !isKnown<ServiceOperationalAttentionSeverity>(value.severity, SEVERITIES)
    || (value.queue_scope !== "organization" && value.queue_scope !== "personal")
    || (value.subject_type !== "organization_configuration"
      && value.subject_type !== "service_obligation_occurrence")
    || !isUuid(value.subject_id)
    || !(value.client_id === null || isUuid(value.client_id))
    || !(value.client_service_id === null || isUuid(value.client_service_id))
    || !(value.service_obligation_id === null
      || isUuid(value.service_obligation_id))
    || !isSafeDisplayText(value.display_title, 180)
    || !isSafeDisplayText(value.display_detail, 500)
    || !(value.context_label === null
      || isSafeDisplayText(value.context_label, 200))
    || !(value.scheduled_on === null || isCanonicalDate(value.scheduled_on))
    || !(value.days_relative === null || Number.isSafeInteger(value.days_relative))
    || !validHandoffTuple(value)
    || !isKnown<ServiceOperationalAttentionActionCode>(
      value.action_code,
      ACTION_CODES,
    )
    || typeof value.can_act !== "boolean") {
    return fail();
  }

  const row = value as ServiceOperationalAttentionRawRow;
  if (!(validConfigurationRow(row) || validOccurrenceRow(row))
    || !validRoleProjection(row, role)) {
    return fail();
  }
  return row;
}

function priorityClass(row: ServiceOperationalAttentionRawRow): number {
  if (row.condition_code === "service_operational_timezone_invalid") return 1;
  if (row.condition_code === "service_occurrence_overdue") return 2;
  return 3;
}

function compareText(left: string, right: string): number {
  return left < right ? -1 : left > right ? 1 : 0;
}

function compareRows(
  left: ServiceOperationalAttentionRawRow,
  right: ServiceOperationalAttentionRawRow,
): number {
  return priorityClass(left) - priorityClass(right)
    || compareText(left.scheduled_on ?? "", right.scheduled_on ?? "")
    || compareText(left.condition_code, right.condition_code)
    || compareText(left.subject_type, right.subject_type)
    || compareText(left.subject_id, right.subject_id);
}

function toViewModel(
  row: ServiceOperationalAttentionRawRow,
): ServiceOperationalAttention {
  return {
    attentionKey: row.attention_key,
    correlationKey: row.correlation_key,
    urgencyWindow: row.urgency_window,
    conditionCode: row.condition_code,
    severity: row.severity,
    queueScope: row.queue_scope,
    subject: { type: row.subject_type, id: row.subject_id },
    navigation: {
      clientId: row.client_id,
      clientServiceId: row.client_service_id,
      serviceObligationId: row.service_obligation_id,
    },
    display: {
      title: row.display_title,
      detail: row.display_detail,
      contextLabel: row.context_label,
    },
    scheduledOn: row.scheduled_on,
    daysRelative: row.days_relative,
    activeTaskHandoff: row.has_active_task_handoff ? {
      status: row.active_task_handoff_status as ActiveTaskHandoffStatus,
      title: row.active_task_handoff_title as string,
      assigneeDisplayName: row.active_task_handoff_assignee_display_name,
    } : null,
    actionCode: row.action_code,
    canAct: row.can_act,
  };
}

export async function loadServiceOperationalAttention(
  limit = 100,
): Promise<ServiceOperationalAttention[]> {
  if (!Number.isSafeInteger(limit) || limit < 1 || limit > 200) return fail();

  let context: Awaited<ReturnType<
    typeof import("@/lib/auth")["getCurrentContext"]
  >>;
  try {
    const { getCurrentContext } = await import("@/lib/auth");
    context = await getCurrentContext();
  } catch {
    return fail();
  }

  const role = context.membership?.role as ServiceAttentionRole;
  if (!isUuid(context.organizationId) || !ROLES.has(role)) return fail();

  let result: { data: unknown; error: unknown };
  try {
    result = await (context.supabase as unknown as {
      rpc: (
        name: string,
        parameters: Record<string, unknown>,
      ) => Promise<{ data: unknown; error: unknown }>;
    }).rpc(RPC_NAME, {
      p_org_id: context.organizationId,
      p_limit: limit,
    });
  } catch {
    return fail();
  }

  if (result.error || !Array.isArray(result.data)
    || result.data.length > limit || result.data.length > 200) {
    return fail();
  }

  const rows: ServiceOperationalAttentionRawRow[] = [];
  const attentionKeys = new Set<string>();
  for (const value of result.data) {
    const row = rowFromDatabase(value, role);
    if (attentionKeys.has(row.attention_key)
      || (rows.length > 0 && compareRows(rows[rows.length - 1], row) > 0)) {
      return fail();
    }
    attentionKeys.add(row.attention_key);
    rows.push(row);
  }

  return rows.map(toViewModel);
}

import "server-only";

export const OPERATIONAL_ATTENTION_SEVERITIES = [
  "critical",
  "action_required",
  "upcoming",
] as const;

export const OPERATIONAL_ATTENTION_KINDS = [
  "system",
  "sales",
  "artwork",
  "financial",
  "production",
] as const;

export const OPERATIONAL_ATTENTION_QUEUE_SCOPES = [
  "personal",
  "organization",
] as const;

export const OPERATIONAL_ATTENTION_CONDITION_CODES = [
  "organization_timezone_invalid",
  "organization_timezone_unconfirmed",
  "sales_inventory_overdue",
  "sales_inventory_due_today",
  "placement_confirmation_required",
  "artwork_request_overdue",
  "artwork_request_due_today",
  "artwork_submission_overdue",
  "artwork_submission_due_today",
  "artwork_revision_overdue",
  "artwork_revision_due_today",
  "artwork_uploaded_intake_waiting",
  "artwork_review_required",
  "artwork_print_release_required",
  "artwork_evidence_conflict",
  "financial_requirement_missing",
  "financial_receipt_clearance_required",
  "financial_receipt_allocation_required",
  "financial_payment_unsatisfied",
  "financial_evidence_conflict",
  "financial_resolve",
  "campaign_production_blocked",
  "campaign_release_required",
  "production_package_required",
  "printer_submission_required",
  "campaign_mailing_record_overdue",
  "campaign_mailing_record_due_today",
  "campaign_mailing_record_upcoming",
  "campaign_completion_required",
  "campaign_renewal_candidate",
] as const;

export const OPERATIONAL_ATTENTION_ACTION_CODES = [
  "campaign_fill_inventory",
  "placement_confirm",
  "artwork_request",
  "artwork_version_record",
  "artwork_review",
  "artwork_release_for_print",
  "financial_requirement_create",
  "financial_receipt_clear",
  "financial_receipt_allocate",
  "financial_resolve",
  "campaign_production_review",
  "campaign_release",
  "production_package_create",
  "printer_submit",
  "campaign_record_mailing",
  "system_investigate",
  "campaign_complete_closeout",
  "renewal_opportunity_create",
] as const;

export type OperationalAttentionSeverity =
  (typeof OPERATIONAL_ATTENTION_SEVERITIES)[number];
export type OperationalAttentionKind =
  (typeof OPERATIONAL_ATTENTION_KINDS)[number];
export type OperationalAttentionQueueScope =
  (typeof OPERATIONAL_ATTENTION_QUEUE_SCOPES)[number];
export type OperationalAttentionConditionCode =
  (typeof OPERATIONAL_ATTENTION_CONDITION_CODES)[number];
export type OperationalAttentionActionCode =
  (typeof OPERATIONAL_ATTENTION_ACTION_CODES)[number];

export type OperationalAttentionRawRow = {
  attention_key: string;
  correlation_key: string;
  navigation_key: string;
  urgency_window: "immediate" | "upcoming";
  condition_code: OperationalAttentionConditionCode;
  kind: OperationalAttentionKind;
  severity: OperationalAttentionSeverity;
  queue_scope: OperationalAttentionQueueScope;
  subject_type: "organization_configuration" | "campaign" | "placement";
  subject_id: string;
  campaign_id: string | null;
  display_title: string;
  display_detail: string;
  context_label: string | null;
  due_on: string | null;
  due_at: string | null;
  days_until_due: number | null;
  action_code: OperationalAttentionActionCode;
  can_act: boolean;
  has_active_task_handoff: boolean;
  active_task_handoff_status: "open" | "in_progress" | null;
  active_task_handoff_title: string | null;
};

export type OperationalAttention = {
  attentionKey: string;
  correlationKey: string;
  navigationKey: string;
  urgencyWindow: "immediate" | "upcoming";
  conditionCode: OperationalAttentionConditionCode;
  kind: OperationalAttentionKind;
  severity: OperationalAttentionSeverity;
  queueScope: OperationalAttentionQueueScope;
  subject: {
    type: OperationalAttentionRawRow["subject_type"];
    id: string;
    campaignId: string | null;
  };
  display: {
    title: string;
    detail: string;
    contextLabel?: string | null;
  };
  deadline: {
    dueOn: string | null;
    dueAt: string | null;
    daysUntilDue: number | null;
  };
  actionCode: OperationalAttentionActionCode;
  canAct: boolean;
  activeTaskHandoff: {
    status: "open" | "in_progress";
    title: string;
  } | null;
};

type OperationalAttentionRole =
  | "owner"
  | "administrator"
  | "finance"
  | "sales_manager"
  | "designer"
  | "salesperson";

type RowRule = {
  kind: OperationalAttentionKind;
  actions: readonly OperationalAttentionActionCode[];
  subjectType: OperationalAttentionRawRow["subject_type"];
  deadline: "none" | "date_overdue" | "date_today" | "date_upcoming" | "timestamp_overdue" | "timestamp_today";
  severities: readonly OperationalAttentionSeverity[];
};

const ROW_KEYS = [
  "attention_key",
  "correlation_key",
  "navigation_key",
  "urgency_window",
  "condition_code",
  "kind",
  "severity",
  "queue_scope",
  "subject_type",
  "subject_id",
  "campaign_id",
  "display_title",
  "display_detail",
  "context_label",
  "due_on",
  "due_at",
  "days_until_due",
  "action_code",
  "can_act",
  "has_active_task_handoff",
  "active_task_handoff_status",
  "active_task_handoff_title",
] as const;

const CONDITION_SET = new Set<string>(OPERATIONAL_ATTENTION_CONDITION_CODES);
const SEVERITY_SET = new Set<string>(OPERATIONAL_ATTENTION_SEVERITIES);
const KIND_SET = new Set<string>(OPERATIONAL_ATTENTION_KINDS);
const QUEUE_SCOPE_SET = new Set<string>(OPERATIONAL_ATTENTION_QUEUE_SCOPES);
const ACTION_SET = new Set<string>(OPERATIONAL_ATTENTION_ACTION_CODES);
const INTERNAL_ROLES = new Set<OperationalAttentionRole>([
  "owner",
  "administrator",
  "finance",
  "sales_manager",
  "designer",
  "salesperson",
]);

const DATE_OVERDUE_CODES = new Set<OperationalAttentionConditionCode>([
  "sales_inventory_overdue",
  "artwork_request_overdue",
  "campaign_mailing_record_overdue",
]);
const DATE_TODAY_CODES = new Set<OperationalAttentionConditionCode>([
  "sales_inventory_due_today",
  "artwork_request_due_today",
  "campaign_mailing_record_due_today",
]);
const TIMESTAMP_OVERDUE_CODES = new Set<OperationalAttentionConditionCode>([
  "artwork_submission_overdue",
  "artwork_revision_overdue",
]);
const TIMESTAMP_TODAY_CODES = new Set<OperationalAttentionConditionCode>([
  "artwork_submission_due_today",
  "artwork_revision_due_today",
]);

const RULES: Record<OperationalAttentionConditionCode, RowRule> = {
  organization_timezone_invalid: rule("system", ["system_investigate"], "organization_configuration", "none", ["critical"]),
  organization_timezone_unconfirmed: rule("system", ["system_investigate"], "organization_configuration", "none", ["critical"]),
  sales_inventory_overdue: rule("sales", ["campaign_fill_inventory"], "campaign", "date_overdue"),
  sales_inventory_due_today: rule("sales", ["campaign_fill_inventory"], "campaign", "date_today"),
  placement_confirmation_required: rule("sales", ["placement_confirm"], "placement"),
  artwork_request_overdue: rule("artwork", ["artwork_request"], "placement", "date_overdue"),
  artwork_request_due_today: rule("artwork", ["artwork_request"], "placement", "date_today"),
  artwork_submission_overdue: rule("artwork", ["artwork_version_record"], "placement", "timestamp_overdue"),
  artwork_submission_due_today: rule("artwork", ["artwork_version_record"], "placement", "timestamp_today"),
  artwork_revision_overdue: rule("artwork", ["artwork_version_record"], "placement", "timestamp_overdue"),
  artwork_revision_due_today: rule("artwork", ["artwork_version_record"], "placement", "timestamp_today"),
  artwork_uploaded_intake_waiting: rule("artwork", ["artwork_version_record"], "placement"),
  artwork_review_required: rule("artwork", ["artwork_review"], "placement"),
  artwork_print_release_required: rule("artwork", ["artwork_release_for_print"], "placement"),
  artwork_evidence_conflict: rule("artwork", ["system_investigate"], "placement", "none", ["critical"]),
  financial_requirement_missing: rule("financial", ["financial_requirement_create"], "placement"),
  financial_receipt_clearance_required: rule("financial", ["financial_receipt_clear"], "placement"),
  financial_receipt_allocation_required: rule("financial", ["financial_receipt_allocate"], "placement"),
  financial_payment_unsatisfied: rule("financial", ["financial_resolve"], "placement"),
  financial_evidence_conflict: rule("financial", ["financial_resolve"], "placement", "none", ["critical"]),
  financial_resolve: rule("financial", ["financial_resolve"], "placement"),
  campaign_production_blocked: rule("production", ["campaign_production_review"], "campaign", "none", ["critical", "action_required"]),
  campaign_release_required: rule("production", ["campaign_release"], "campaign"),
  production_package_required: rule("production", ["production_package_create"], "campaign"),
  printer_submission_required: rule("production", ["printer_submit"], "campaign"),
  campaign_mailing_record_overdue: rule("production", ["campaign_record_mailing"], "campaign", "date_overdue"),
  campaign_mailing_record_due_today: rule("production", ["campaign_record_mailing"], "campaign", "date_today"),
  campaign_mailing_record_upcoming: rule("production", ["campaign_record_mailing"], "campaign", "date_upcoming"),
  campaign_completion_required: rule("production", ["campaign_complete_closeout"], "campaign"),
  campaign_renewal_candidate: rule("sales", ["renewal_opportunity_create"], "placement"),
};

const CANONICAL_UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const ATTENTION_KEY = /^oa1_[0-9a-f]{64}$/;
const CORRELATION_KEY = /^cc1_[0-9a-f]{64}$/;
const NAVIGATION_KEY = /^ccn1_[0-9a-f]{64}$/;
const CANONICAL_DATE = /^(\d{4})-(\d{2})-(\d{2})$/;
const EXPLICIT_OFFSET_TIMESTAMP = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?(?:Z|[+-]\d{2}:\d{2})$/;
const UUID_IN_TEXT = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/i;
const UNSAFE_TEXT = /[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]|(?:https?:\/\/|www\.)|(?:sqlstate|membership_id|actor_id|storage_object|receipt_id|allocation_id|waiver_id)/i;

function rule(
  kind: OperationalAttentionKind,
  actions: readonly OperationalAttentionActionCode[],
  subjectType: OperationalAttentionRawRow["subject_type"],
  deadline: RowRule["deadline"] = "none",
  severities: readonly OperationalAttentionSeverity[] = ["action_required"],
): RowRule {
  return { kind, actions, subjectType, deadline, severities };
}

function isKnown<T extends string>(value: unknown, values: Set<string>): value is T {
  return typeof value === "string" && values.has(value);
}

export function isOperationalAttentionSeverity(
  value: unknown,
): value is OperationalAttentionSeverity {
  return isKnown(value, SEVERITY_SET);
}

export function isOperationalAttentionKind(
  value: unknown,
): value is OperationalAttentionKind {
  return isKnown(value, KIND_SET);
}

export function isOperationalAttentionQueueScope(
  value: unknown,
): value is OperationalAttentionQueueScope {
  return isKnown(value, QUEUE_SCOPE_SET);
}

export function isOperationalAttentionActionCode(
  value: unknown,
): value is OperationalAttentionActionCode {
  return isKnown(value, ACTION_SET);
}

export function isOperationalAttentionConditionCode(
  value: unknown,
): value is OperationalAttentionConditionCode {
  return isKnown(value, CONDITION_SET);
}

function isExactDataRecord(value: unknown): value is Record<string, unknown> {
  if (typeof value !== "object" || value === null) return false;
  const prototype = Object.getPrototypeOf(value);
  if (prototype !== Object.prototype && prototype !== null) return false;
  if (Object.getOwnPropertySymbols(value).length !== 0) return false;
  const names = Object.getOwnPropertyNames(value);
  if (names.length !== ROW_KEYS.length) return false;
  const expected = new Set<string>(ROW_KEYS);
  if (!names.every((name) => expected.has(name))) return false;
  return names.every((name) => {
    const descriptor = Object.getOwnPropertyDescriptor(value, name);
    return descriptor !== undefined && "value" in descriptor;
  });
}

function isCanonicalUuid(value: unknown): value is string {
  return typeof value === "string" && CANONICAL_UUID.test(value);
}

function isCanonicalDate(value: unknown): value is string {
  if (typeof value !== "string") return false;
  const match = CANONICAL_DATE.exec(value);
  if (!match) return false;
  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  if (year < 1 || month < 1 || month > 12 || day < 1 || day > 31) return false;
  const date = new Date(0);
  date.setUTCFullYear(year, month - 1, day);
  date.setUTCHours(0, 0, 0, 0);
  return date.getUTCFullYear() === year
    && date.getUTCMonth() === month - 1
    && date.getUTCDate() === day;
}

function isExplicitOffsetTimestamp(value: unknown): value is string {
  return typeof value === "string"
    && EXPLICIT_OFFSET_TIMESTAMP.test(value)
    && Number.isFinite(Date.parse(value));
}

function isSafeText(value: unknown, maximum: number): value is string {
  return typeof value === "string"
    && value.length >= 1
    && value.length <= maximum
    && value.trim() === value
    && !UUID_IN_TEXT.test(value)
    && !UNSAFE_TEXT.test(value);
}

function hasValidDeadline(row: Record<string, unknown>, ruleValue: RowRule): boolean {
  const days = row.days_until_due;
  if (!(days === null || (Number.isInteger(days) && Math.abs(days as number) <= 3_652_058))) {
    return false;
  }

  if (ruleValue.deadline === "none") {
    return row.due_on === null && row.due_at === null && days === null;
  }
  if (ruleValue.deadline === "date_overdue") {
    return isCanonicalDate(row.due_on) && row.due_at === null
      && typeof days === "number" && days < 0;
  }
  if (ruleValue.deadline === "date_today") {
    return isCanonicalDate(row.due_on) && row.due_at === null && days === 0;
  }
  if (ruleValue.deadline === "date_upcoming") {
    return isCanonicalDate(row.due_on) && row.due_at === null
      && typeof days === "number" && days >= 1 && days <= 7;
  }
  if (ruleValue.deadline === "timestamp_overdue") {
    return row.due_on === null && isExplicitOffsetTimestamp(row.due_at)
      && typeof days === "number" && days <= 0;
  }
  return row.due_on === null && isExplicitOffsetTimestamp(row.due_at)
    && days === 0;
}

function isRoleSafeRow(
  row: OperationalAttentionRawRow,
  role?: OperationalAttentionRole,
): boolean {
  if (!role) return true;

  if (row.queue_scope === "personal" && role !== "salesperson") return false;
  if (role === "salesperson" && row.queue_scope !== "personal") return false;

  if (row.condition_code === "organization_timezone_unconfirmed") {
    return role === "owner" || role === "administrator"
      ? row.can_act
        && row.display_title === "Organization timezone confirmation required"
        && row.display_detail === "Confirm the Organization timezone before relying on local calendar urgency."
      : !row.can_act
        && row.display_title === "Organization setup requires administrator attention"
        && row.display_detail === "An administrator must confirm Organization setup before Atlas can report a healthy workspace.";
  }

  if (row.condition_code === "organization_timezone_invalid") {
    return role === "owner" || role === "administrator"
      ? row.can_act
      : !row.can_act;
  }

  if (role === "salesperson" && row.kind === "financial") {
    return row.condition_code === "financial_resolve"
      && row.display_title === "Payment coordination required"
      && row.display_detail === "Payment action is required before this reservation can progress."
      && row.action_code === "financial_resolve"
      && !row.can_act;
  }

  if ((role === "sales_manager" || role === "designer")
    && row.kind === "financial") return false;

  if (role === "designer" && row.condition_code === "campaign_renewal_candidate") {
    return false;
  }

  if ((role === "sales_manager" || role === "designer")
    && row.condition_code === "campaign_production_blocked"
    && row.display_detail.startsWith("Financial")) {
    return row.display_detail === "Financial requirements are blocking production."
      && !row.can_act;
  }

  if (role === "finance" && row.kind !== "financial") return false;
  return true;
}

function validateOperationalAttentionRow(
  value: unknown,
  role?: OperationalAttentionRole,
): OperationalAttentionRawRow | null {
  if (!isExactDataRecord(value)
    || !ATTENTION_KEY.test(String(value.attention_key))
    || !CORRELATION_KEY.test(String(value.correlation_key))
    || !NAVIGATION_KEY.test(String(value.navigation_key))
    || (value.urgency_window !== "immediate" && value.urgency_window !== "upcoming")
    || !isOperationalAttentionConditionCode(value.condition_code)
    || !isOperationalAttentionKind(value.kind)
    || !isOperationalAttentionSeverity(value.severity)
    || !isOperationalAttentionQueueScope(value.queue_scope)
    || !isCanonicalUuid(value.subject_id)
    || !(value.campaign_id === null || isCanonicalUuid(value.campaign_id))
    || !isSafeText(value.display_title, 160)
    || !isSafeText(value.display_detail, 500)
    || !(value.context_label === null || isSafeText(value.context_label, 200))
    || !isOperationalAttentionActionCode(value.action_code)
    || typeof value.can_act !== "boolean"
    || typeof value.has_active_task_handoff !== "boolean") {
    return null;
  }

  if (value.has_active_task_handoff
    ? !((value.active_task_handoff_status === "open"
      || value.active_task_handoff_status === "in_progress")
      && isSafeText(value.active_task_handoff_title, 200))
    : value.active_task_handoff_status !== null
      || value.active_task_handoff_title !== null) return null;

  const ruleValue = RULES[value.condition_code];
  if (value.kind !== ruleValue.kind
    || value.subject_type !== ruleValue.subjectType
    || !ruleValue.severities.includes(value.severity)
    || !ruleValue.actions.includes(value.action_code)
    || !hasValidDeadline(value, ruleValue)
    || (value.condition_code.endsWith("_upcoming")
      ? value.urgency_window !== "upcoming"
      : value.urgency_window !== "immediate")
    || (value.subject_type === "campaign"
      ? value.campaign_id !== value.subject_id
      : value.subject_type === "placement"
        ? value.campaign_id === null
        : value.campaign_id !== null)) {
    return null;
  }

  const row = value as OperationalAttentionRawRow;
  return isRoleSafeRow(row, role) ? row : null;
}

export function isOperationalAttentionRow(
  value: unknown,
): value is OperationalAttentionRawRow {
  return validateOperationalAttentionRow(value) !== null;
}

function priorityClass(row: OperationalAttentionRawRow): number {
  if (row.severity === "critical") return 1;
  if (DATE_OVERDUE_CODES.has(row.condition_code)
    || TIMESTAMP_OVERDUE_CODES.has(row.condition_code)) return 2;
  if (DATE_TODAY_CODES.has(row.condition_code)
    || TIMESTAMP_TODAY_CODES.has(row.condition_code)) return 3;
  if (row.urgency_window === "upcoming") return 5;
  if (row.severity === "action_required") return 4;
  return 5;
}

function validateRows(
  value: unknown,
  limit: number,
  role: OperationalAttentionRole,
): OperationalAttentionRawRow[] {
  if (!Array.isArray(value) || value.length > limit || value.length > 200) {
    throw new OperationalAttentionQueryError();
  }

  const rows: OperationalAttentionRawRow[] = [];
  const keys = new Set<string>();
  let previousPriority = 0;
  for (const candidate of value) {
    const row = validateOperationalAttentionRow(candidate, role);
    if (!row || keys.has(row.attention_key)) {
      throw new OperationalAttentionQueryError();
    }
    const priority = priorityClass(row);
    if (priority < previousPriority) throw new OperationalAttentionQueryError();
    previousPriority = priority;
    keys.add(row.attention_key);
    rows.push(row);
  }
  return rows;
}

function toViewModel(row: OperationalAttentionRawRow): OperationalAttention {
  return {
    attentionKey: row.attention_key,
    correlationKey: row.correlation_key,
    navigationKey: row.navigation_key,
    urgencyWindow: row.urgency_window,
    conditionCode: row.condition_code,
    kind: row.kind,
    severity: row.severity,
    queueScope: row.queue_scope,
    subject: {
      type: row.subject_type,
      id: row.subject_id,
      campaignId: row.campaign_id,
    },
    display: {
      title: row.display_title,
      detail: row.display_detail,
      contextLabel: row.context_label,
    },
    deadline: {
      dueOn: row.due_on,
      dueAt: row.due_at === null ? null : new Date(row.due_at).toISOString(),
      daysUntilDue: row.days_until_due,
    },
    actionCode: row.action_code,
    canAct: row.can_act,
    activeTaskHandoff: row.has_active_task_handoff ? {
      status: row.active_task_handoff_status as "open" | "in_progress",
      title: row.active_task_handoff_title as string,
    } : null,
  };
}

export class OperationalAttentionQueryError extends Error {
  constructor() {
    super("Operational attention could not be loaded.");
    this.name = "OperationalAttentionQueryError";
  }
}

function isLimit(value: unknown): value is number {
  return Number.isInteger(value) && (value as number) >= 1 && (value as number) <= 200;
}

export async function loadOperationalAttention(
  limit = 100,
): Promise<OperationalAttention[]> {
  if (!isLimit(limit)) throw new OperationalAttentionQueryError();

  const { getCurrentContext } = await import("@/lib/auth");
  const context = await getCurrentContext();
  const role = context.membership?.role;
  if (!INTERNAL_ROLES.has(role as OperationalAttentionRole)) {
    throw new OperationalAttentionQueryError();
  }

  const result = await (context.supabase as unknown as {
    rpc: (
      name: string,
      parameters: Record<string, unknown>,
    ) => Promise<{ data: unknown; error: unknown }>;
  }).rpc("get_command_center_operational_attention", {
    p_org_id: context.organizationId,
    p_limit: limit,
  });

  if (result.error) throw new OperationalAttentionQueryError();
  return validateRows(
    result.data,
    limit,
    role as OperationalAttentionRole,
  ).map(toViewModel);
}

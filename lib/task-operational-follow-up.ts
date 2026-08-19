import "server-only";

import {
  TASK_ORIGINS,
  TASK_PRIORITIES,
  TASK_RELATED_ENTITY_TYPES,
  type TaskInternalRole,
  type TaskOrigin,
  type TaskPriority,
  type TaskRelatedEntityType,
} from "@/lib/task-read-model";
import { hasUnsafeDisplayIdentifier } from "@/lib/validation";

export const TASK_OPERATIONAL_FOLLOW_UP_STATUSES = [
  "open",
  "in_progress",
] as const;

export type TaskOperationalFollowUpStatus =
  (typeof TASK_OPERATIONAL_FOLLOW_UP_STATUSES)[number];

export type TaskOperationalFollowUp = {
  taskId: string;
  correlationKey: string;
  urgencyWindow: "immediate";
  title: string;
  titleRedacted: boolean;
  status: TaskOperationalFollowUpStatus;
  priority: TaskPriority;
  dueAt: string | null;
  isOverdue: boolean;
  assigneeInactive: boolean;
  assigneeDisplayName: string | null;
  relatedEntityType: TaskRelatedEntityType | null;
  relatedDisplayLabel: string | null;
  origin: TaskOrigin;
  createdAt: string;
  capabilities: {
    canReassign: boolean;
    canComplete: boolean;
  };
};

const ROW_KEYS = [
  "task_id",
  "correlation_key",
  "urgency_window",
  "title",
  "title_redacted",
  "status",
  "priority",
  "due_at",
  "is_overdue",
  "assignee_inactive",
  "assignee_display_name",
  "related_entity_type",
  "related_display_label",
  "origin",
  "created_at",
  "can_reassign",
  "can_complete",
] as const;

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
const CORRELATION_KEY = /^cc1_[0-9a-f]{64}$/;
const OFFSET_TIMESTAMP = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?(?:Z|[+-]\d{2}:\d{2})$/;
const UNSAFE_TEXT = /[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f<>]/;
const UUID_IN_TEXT = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/i;
const INTERNAL_TOKEN = /(?:sqlstate|membership_id|profile_id|user_id|receipt_id|operation_id|source_attention_key|attention_key|event_id)/i;
const EMAILISH = /\S+@\S+/;
const STATUS_SET = new Set<string>(TASK_OPERATIONAL_FOLLOW_UP_STATUSES);
const PRIORITY_SET = new Set<string>(TASK_PRIORITIES);
const ORIGIN_SET = new Set<string>(TASK_ORIGINS);
const RELATED_SET = new Set<string>(TASK_RELATED_ENTITY_TYPES);
const ROLE_SET = new Set<TaskInternalRole>([
  "owner",
  "administrator",
  "sales_manager",
  "salesperson",
  "designer",
  "finance",
]);

const ROLE_RELATIONS: Record<TaskInternalRole, ReadonlySet<TaskRelatedEntityType>> = {
  owner: new Set(TASK_RELATED_ENTITY_TYPES),
  administrator: new Set(TASK_RELATED_ENTITY_TYPES),
  sales_manager: new Set([
    "campaign", "advertiser", "opportunity", "placement", "artwork_package",
    "client", "client_service", "service_obligation", "service_obligation_occurrence",
  ]),
  finance: new Set([
    "campaign", "advertiser", "opportunity", "placement", "payment_receipt",
    "client", "client_service",
  ]),
  designer: new Set([
    "campaign", "placement", "artwork_package", "production_package", "printer_submission",
  ]),
  salesperson: new Set([
    "campaign", "advertiser", "opportunity", "placement", "artwork_package",
    "client", "client_service", "service_obligation", "service_obligation_occurrence",
  ]),
};

function isExactDataRecord(
  value: unknown,
): value is Record<(typeof ROW_KEYS)[number], unknown> {
  if (typeof value !== "object" || value === null || Array.isArray(value)) return false;
  const prototype = Object.getPrototypeOf(value);
  if (prototype !== Object.prototype && prototype !== null) return false;
  const ownKeys = Reflect.ownKeys(value);
  if (ownKeys.length !== ROW_KEYS.length) return false;
  if (ownKeys.some((key) => typeof key !== "string" || !ROW_KEYS.includes(
    key as (typeof ROW_KEYS)[number],
  ))) return false;
  const descriptors = Object.getOwnPropertyDescriptors(value);
  return ROW_KEYS.every((key) => {
    const descriptor = descriptors[key];
    return descriptor !== undefined
      && Object.hasOwn(descriptor, "value")
      && descriptor.enumerable === true
      && descriptor.get === undefined
      && descriptor.set === undefined;
  });
}

function isUuid(value: unknown): value is string {
  return typeof value === "string" && UUID.test(value);
}

function isTimestamp(value: unknown): value is string {
  return typeof value === "string"
    && OFFSET_TIMESTAMP.test(value)
    && Number.isFinite(Date.parse(value));
}

function isSafeTaskText(value: unknown, maximum: number): value is string {
  return typeof value === "string"
    && value.length >= 1
    && value.length <= maximum
    && value.trim() === value
    && !UNSAFE_TEXT.test(value);
}

function isSafeDisplayText(value: unknown, maximum: number): value is string {
  return isSafeTaskText(value, maximum)
    && !UUID_IN_TEXT.test(value)
    && !INTERNAL_TOKEN.test(value)
    && !EMAILISH.test(value)
    && !/(?:https?:\/\/|www\.)/i.test(value)
    && !hasUnsafeDisplayIdentifier(value);
}

function isKnown<T extends string>(
  value: unknown,
  set: ReadonlySet<string>,
): value is T {
  return typeof value === "string" && set.has(value);
}

function validateRow(
  value: unknown,
  role: TaskInternalRole,
  now: number,
): TaskOperationalFollowUp | null {
  if (!isExactDataRecord(value)
    || !isUuid(value.task_id)
    || typeof value.correlation_key !== "string"
    || !CORRELATION_KEY.test(value.correlation_key)
    || value.urgency_window !== "immediate"
    || !isSafeTaskText(value.title, 200)
    || typeof value.title_redacted !== "boolean"
    || !isKnown<TaskOperationalFollowUpStatus>(value.status, STATUS_SET)
    || !isKnown<TaskPriority>(value.priority, PRIORITY_SET)
    || !(value.due_at === null || isTimestamp(value.due_at))
    || typeof value.is_overdue !== "boolean"
    || typeof value.assignee_inactive !== "boolean"
    || !(value.assignee_display_name === null
      || isSafeDisplayText(value.assignee_display_name, 200))
    || !isKnown<TaskOrigin>(value.origin, ORIGIN_SET)
    || !isTimestamp(value.created_at)
    || typeof value.can_reassign !== "boolean"
    || typeof value.can_complete !== "boolean") {
    return null;
  }

  if (value.title_redacted && value.title !== "Restricted Task follow-up") return null;
  const safeTitle = isSafeDisplayText(value.title, 200)
    ? value.title
    : "Restricted Task follow-up";

  if ((value.related_entity_type === null) !== (value.related_display_label === null)) {
    return null;
  }
  if (value.related_entity_type !== null
    && (!isKnown<TaskRelatedEntityType>(value.related_entity_type, RELATED_SET)
      || !ROLE_RELATIONS[role].has(value.related_entity_type)
      || !isSafeDisplayText(value.related_display_label, 500))) {
    return null;
  }
  if (value.assignee_inactive
    && (value.assignee_display_name === null
      || !value.assignee_display_name.endsWith(" (inactive)"))) {
    return null;
  }
  if (value.is_overdue
    && (value.due_at === null || Date.parse(value.due_at) >= now)) {
    return null;
  }
  if (!value.is_overdue
    && value.due_at !== null
    && Date.parse(value.due_at) < now - 1_000) {
    return null;
  }
  if (!value.is_overdue
    && value.priority !== "urgent"
    && !value.assignee_inactive) {
    return null;
  }
  const expectedServiceOccurrenceReassign = value.origin === "service_occurrence"
    && role !== "owner"
    && role !== "administrator";
  const hiddenPersonalTask = !value.can_reassign && !value.can_complete;
  if (!hiddenPersonalTask && (
    !value.can_complete
    || value.can_reassign === expectedServiceOccurrenceReassign
  )) return null;

  return {
    taskId: value.task_id,
    correlationKey: value.correlation_key,
    urgencyWindow: value.urgency_window,
    title: safeTitle,
    titleRedacted: value.title_redacted || safeTitle !== value.title,
    status: value.status,
    priority: value.priority,
    dueAt: value.due_at === null ? null : new Date(value.due_at).toISOString(),
    isOverdue: value.is_overdue,
    assigneeInactive: value.assignee_inactive,
    assigneeDisplayName: value.assignee_display_name,
    relatedEntityType: value.related_entity_type as TaskRelatedEntityType | null,
    relatedDisplayLabel: value.related_display_label as string | null,
    origin: value.origin,
    createdAt: new Date(value.created_at).toISOString(),
    capabilities: {
      canReassign: value.can_reassign,
      canComplete: value.can_complete,
    },
  };
}

function priorityClass(value: TaskOperationalFollowUp): number {
  if (value.isOverdue) return 0;
  if (value.assigneeInactive) return 1;
  return 2;
}

function compareRows(
  left: TaskOperationalFollowUp,
  right: TaskOperationalFollowUp,
): number {
  const classOrder = priorityClass(left) - priorityClass(right);
  if (classOrder !== 0) return classOrder;
  if (left.isOverdue && right.isOverdue) {
    const overdueOrder = Date.parse(left.dueAt as string)
      - Date.parse(right.dueAt as string);
    if (overdueOrder !== 0) return overdueOrder;
  }
  const dueOrder = left.dueAt === null
    ? right.dueAt === null ? 0 : 1
    : right.dueAt === null ? -1 : Date.parse(left.dueAt) - Date.parse(right.dueAt);
  return dueOrder
    || Date.parse(left.createdAt) - Date.parse(right.createdAt)
    || left.taskId.localeCompare(right.taskId);
}

function validateRows(
  value: unknown,
  role: TaskInternalRole,
  limit: number,
): TaskOperationalFollowUp[] {
  if (!Array.isArray(value) || value.length > limit || value.length > 200) {
    throw new TaskOperationalFollowUpQueryError();
  }
  const now = Date.now();
  const ids = new Set<string>();
  const rows: TaskOperationalFollowUp[] = [];
  for (const candidate of value) {
    const row = validateRow(candidate, role, now);
    if (!row || ids.has(row.taskId)
      || (rows.length > 0 && compareRows(rows[rows.length - 1], row) > 0)) {
      throw new TaskOperationalFollowUpQueryError();
    }
    ids.add(row.taskId);
    rows.push(row);
  }
  return rows;
}

export class TaskOperationalFollowUpQueryError extends Error {
  constructor() {
    super("Task operational follow-up could not be loaded.");
    this.name = "TaskOperationalFollowUpQueryError";
  }
}

export async function loadTaskOperationalFollowUp(
  limit = 100,
): Promise<TaskOperationalFollowUp[]> {
  if (!Number.isInteger(limit) || limit < 1 || limit > 200) {
    throw new TaskOperationalFollowUpQueryError();
  }

  let context: Awaited<ReturnType<
    typeof import("@/lib/auth")["getCurrentContext"]
  >>;
  try {
    const { getCurrentContext } = await import("@/lib/auth");
    context = await getCurrentContext();
  } catch {
    throw new TaskOperationalFollowUpQueryError();
  }
  if (!isUuid(context.organizationId)
    || !isUuid(context.membership?.id)
    || !ROLE_SET.has(context.membership?.role as TaskInternalRole)) {
    throw new TaskOperationalFollowUpQueryError();
  }

  let result: { data: unknown; error: unknown };
  try {
    result = await (context.supabase as unknown as {
      rpc: (
        name: string,
        parameters: Record<string, unknown>,
      ) => Promise<{ data: unknown; error: unknown }>;
    }).rpc("get_command_center_task_follow_up", {
      p_org_id: context.organizationId,
      p_limit: limit,
    });
  } catch {
    throw new TaskOperationalFollowUpQueryError();
  }

  if (result.error) throw new TaskOperationalFollowUpQueryError();
  return validateRows(
    result.data,
    context.membership.role as TaskInternalRole,
    limit,
  );
}

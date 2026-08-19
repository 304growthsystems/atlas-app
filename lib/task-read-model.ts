import "server-only";

export const TASK_SCOPES = ["active", "completed", "canceled", "all"] as const;
export const TASK_STATUSES = ["open", "in_progress", "completed", "canceled"] as const;
export const TASK_PRIORITIES = ["normal", "high", "urgent"] as const;
export const TASK_ORIGINS = [
  "manual",
  "from_attention",
  "automation_handoff",
  "service_occurrence",
] as const;
export const TASK_RELATED_ENTITY_TYPES = [
  "campaign",
  "advertiser",
  "opportunity",
  "placement",
  "artwork_package",
  "payment_receipt",
  "production_package",
  "printer_submission",
  "client",
  "client_service",
  "service_obligation",
  "service_obligation_occurrence",
] as const;

export type TaskScope = (typeof TASK_SCOPES)[number];
export type TaskStatus = (typeof TASK_STATUSES)[number];
export type TaskPriority = (typeof TASK_PRIORITIES)[number];
export type TaskOrigin = (typeof TASK_ORIGINS)[number];
export type TaskRelatedEntityType = (typeof TASK_RELATED_ENTITY_TYPES)[number];
export type TaskInternalRole =
  | "owner"
  | "administrator"
  | "sales_manager"
  | "salesperson"
  | "designer"
  | "finance";

export type Task = {
  taskId: string;
  title: string;
  description: string | null;
  status: TaskStatus;
  priority: TaskPriority;
  dueAt: string | null;
  isOverdue: boolean;
  assigneeDisplayName: string | null;
  hasAssignee: boolean;
  relatedEntityType: TaskRelatedEntityType | null;
  relatedDisplayLabel: string | null;
  origin: TaskOrigin;
  createdAt: string;
  updatedAt: string;
  completedAt: string | null;
  canceledAt: string | null;
  capabilities: {
    canStart: boolean;
    canReturnToOpen: boolean;
    canComplete: boolean;
    canCancel: boolean;
    canReassign: boolean;
    canEditDetails: boolean;
    canChangeDueAt: boolean;
    canChangePriority: boolean;
    canChangeRelation: boolean;
  };
};

export type TaskAssignableMember = {
  membershipId: string;
  displayName: string;
  role: TaskInternalRole;
};

const TASK_ROW_KEYS = [
  "task_id",
  "title",
  "description",
  "status",
  "priority",
  "due_at",
  "is_overdue",
  "assignee_display_name",
  "has_assignee",
  "related_entity_type",
  "related_display_label",
  "origin",
  "created_at",
  "updated_at",
  "completed_at",
  "canceled_at",
  "can_start",
  "can_return_to_open",
  "can_complete",
  "can_cancel",
  "can_reassign",
  "can_edit_details",
  "can_change_due_at",
  "can_change_priority",
  "can_change_relation",
] as const;

const ASSIGNABLE_ROW_KEYS = ["membership_id", "display_name", "role"] as const;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
const OFFSET_TIMESTAMP = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?(?:Z|[+-]\d{2}:\d{2})$/;
const UNSAFE_TEXT = /[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f<>]/;
const UUID_IN_TEXT = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/i;
const INTERNAL_TOKEN = /(?:sqlstate|membership_id|profile_id|user_id|receipt_id|operation_id|source_attention_key)/i;
const STATUS_SET = new Set<string>(TASK_STATUSES);
const PRIORITY_SET = new Set<string>(TASK_PRIORITIES);
const ORIGIN_SET = new Set<string>(TASK_ORIGINS);
const RELATED_SET = new Set<string>(TASK_RELATED_ENTITY_TYPES);
const SCOPE_SET = new Set<string>(TASK_SCOPES);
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

const ASSIGNABLE_ROLES: Record<TaskInternalRole, ReadonlySet<TaskInternalRole>> = {
  owner: ROLE_SET,
  administrator: ROLE_SET,
  sales_manager: new Set([
    "owner", "administrator", "sales_manager", "salesperson", "designer",
  ]),
  finance: new Set(["owner", "administrator", "finance"]),
  designer: new Set(["owner", "administrator", "designer"]),
  salesperson: new Set(["salesperson"]),
};

function isExactDataRecord(
  value: unknown,
  keys: readonly string[],
): value is Record<string, unknown> {
  if (typeof value !== "object" || value === null || Array.isArray(value)) return false;
  const prototype = Object.getPrototypeOf(value);
  if (prototype !== Object.prototype && prototype !== null) return false;
  const ownKeys = Reflect.ownKeys(value);
  if (ownKeys.length !== keys.length) return false;
  if (ownKeys.some((key) => typeof key !== "string" || !keys.includes(key))) return false;
  const descriptors = Object.getOwnPropertyDescriptors(value);
  return keys.every((key) => {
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
    && !/(?:https?:\/\/|www\.)/i.test(value);
}

function isKnown<T extends string>(value: unknown, set: ReadonlySet<string>): value is T {
  return typeof value === "string" && set.has(value);
}

function expectedCapability(
  status: TaskStatus,
  capability: string,
  origin: TaskOrigin,
  role: TaskInternalRole,
): boolean {
  if (status === "completed" || status === "canceled") return false;
  if (capability === "can_start") return status === "open";
  if (capability === "can_return_to_open") return status === "in_progress";
  if (capability === "can_change_relation" && origin === "service_occurrence") return false;
  if (capability === "can_reassign" && origin === "service_occurrence") {
    return role === "owner" || role === "administrator";
  }
  return true;
}

function validateTaskRow(
  value: unknown,
  role: TaskInternalRole,
  now: number,
): Task | null {
  if (!isExactDataRecord(value, TASK_ROW_KEYS)
    || !isUuid(value.task_id)
    || !isSafeTaskText(value.title, 200)
    || !(value.description === null || isSafeTaskText(value.description, 4000))
    || !isKnown<TaskStatus>(value.status, STATUS_SET)
    || !isKnown<TaskPriority>(value.priority, PRIORITY_SET)
    || !(value.due_at === null || isTimestamp(value.due_at))
    || typeof value.is_overdue !== "boolean"
    || typeof value.has_assignee !== "boolean"
    || !(value.assignee_display_name === null
      || isSafeDisplayText(value.assignee_display_name, 200))
    || !isKnown<TaskOrigin>(value.origin, ORIGIN_SET)
    || !isTimestamp(value.created_at)
    || !isTimestamp(value.updated_at)
    || !(value.completed_at === null || isTimestamp(value.completed_at))
    || !(value.canceled_at === null || isTimestamp(value.canceled_at))) {
    return null;
  }

  if (value.has_assignee !== (value.assignee_display_name !== null)) return null;
  if ((value.related_entity_type === null) !== (value.related_display_label === null)) return null;
  if (value.related_entity_type !== null) {
    if (!isKnown<TaskRelatedEntityType>(value.related_entity_type, RELATED_SET)
      || !ROLE_RELATIONS[role].has(value.related_entity_type)
      || !isSafeDisplayText(value.related_display_label, 500)) return null;
  }

  const active = value.status === "open" || value.status === "in_progress";
  if (active && (value.completed_at !== null || value.canceled_at !== null)) return null;
  if (value.status === "completed"
    && (value.completed_at === null || value.canceled_at !== null)) return null;
  if (value.status === "canceled"
    && (value.canceled_at === null || value.completed_at !== null)) return null;
  if (value.is_overdue
    && (!active || value.due_at === null || Date.parse(value.due_at) >= now)) return null;
  if (!value.is_overdue && (!active || value.due_at === null)) {
    // Terminal and undated Tasks can never be overdue.
  } else if (!value.is_overdue
    && value.due_at !== null
    && Date.parse(value.due_at) < now - 1_000) return null;

  const capabilityFields = TASK_ROW_KEYS.slice(16);
  const capabilityValues = capabilityFields.map((field) => value[field]);
  const allCapabilitiesDenied = capabilityValues.every((capability) => capability === false);
  for (const field of capabilityFields) {
    if (typeof value[field] !== "boolean"
      || (!allCapabilitiesDenied
        && value[field] !== expectedCapability(
          value.status,
          field,
          value.origin,
          role,
        ))) return null;
  }

  return {
    taskId: value.task_id,
    title: value.title,
    description: value.description,
    status: value.status,
    priority: value.priority,
    dueAt: value.due_at === null ? null : new Date(value.due_at).toISOString(),
    isOverdue: value.is_overdue,
    assigneeDisplayName: value.assignee_display_name,
    hasAssignee: value.has_assignee,
    relatedEntityType: value.related_entity_type as TaskRelatedEntityType | null,
    relatedDisplayLabel: value.related_display_label as string | null,
    origin: value.origin,
    createdAt: new Date(value.created_at).toISOString(),
    updatedAt: new Date(value.updated_at).toISOString(),
    completedAt: value.completed_at === null ? null : new Date(value.completed_at).toISOString(),
    canceledAt: value.canceled_at === null ? null : new Date(value.canceled_at).toISOString(),
    capabilities: {
      canStart: value.can_start as boolean,
      canReturnToOpen: value.can_return_to_open as boolean,
      canComplete: value.can_complete as boolean,
      canCancel: value.can_cancel as boolean,
      canReassign: value.can_reassign as boolean,
      canEditDetails: value.can_edit_details as boolean,
      canChangeDueAt: value.can_change_due_at as boolean,
      canChangePriority: value.can_change_priority as boolean,
      canChangeRelation: value.can_change_relation as boolean,
    },
  };
}

const PRIORITY_ORDER: Record<TaskPriority, number> = { urgent: 0, high: 1, normal: 2 };

function compareTasks(left: Task, right: Task, scope: TaskScope): number {
  if (scope === "completed") {
    return Date.parse(right.completedAt as string) - Date.parse(left.completedAt as string)
      || left.taskId.localeCompare(right.taskId);
  }
  if (scope === "canceled") {
    return Date.parse(right.canceledAt as string) - Date.parse(left.canceledAt as string)
      || left.taskId.localeCompare(right.taskId);
  }
  const leftActive = left.status === "open" || left.status === "in_progress";
  const rightActive = right.status === "open" || right.status === "in_progress";
  if (leftActive !== rightActive) return leftActive ? -1 : 1;
  if (!leftActive) {
    const leftTerminal = Date.parse((left.completedAt ?? left.canceledAt) as string);
    const rightTerminal = Date.parse((right.completedAt ?? right.canceledAt) as string);
    return rightTerminal - leftTerminal || left.taskId.localeCompare(right.taskId);
  }
  return PRIORITY_ORDER[left.priority] - PRIORITY_ORDER[right.priority]
    || Number(right.isOverdue) - Number(left.isOverdue)
    || (left.dueAt === null ? 1 : right.dueAt === null ? -1
      : Date.parse(left.dueAt) - Date.parse(right.dueAt))
    || Date.parse(left.createdAt) - Date.parse(right.createdAt)
    || left.taskId.localeCompare(right.taskId);
}

function validateTaskRows(
  value: unknown,
  role: TaskInternalRole,
  scope: TaskScope,
  limit: number,
): Task[] {
  if (!Array.isArray(value) || value.length > limit || value.length > 200) {
    throw new TaskQueryError();
  }
  const now = Date.now();
  const ids = new Set<string>();
  const rows: Task[] = [];
  for (const candidate of value) {
    const row = validateTaskRow(candidate, role, now);
    if (!row || ids.has(row.taskId)
      || (scope === "active" && !["open", "in_progress"].includes(row.status))
      || (scope === "completed" && row.status !== "completed")
      || (scope === "canceled" && row.status !== "canceled")) {
      throw new TaskQueryError();
    }
    if (rows.length > 0 && compareTasks(rows[rows.length - 1], row, scope) > 0) {
      throw new TaskQueryError();
    }
    ids.add(row.taskId);
    rows.push(row);
  }
  return rows;
}

function validateAssignableRows(
  value: unknown,
  actorRole: TaskInternalRole,
  actorMembershipId: string,
): TaskAssignableMember[] {
  if (!Array.isArray(value) || value.length > 10_000) throw new TaskQueryError();
  const ids = new Set<string>();
  const rows: TaskAssignableMember[] = [];
  for (const candidate of value) {
    if (!isExactDataRecord(candidate, ASSIGNABLE_ROW_KEYS)
      || !isUuid(candidate.membership_id)
      || !isSafeDisplayText(candidate.display_name, 160)
      || !isKnown<TaskInternalRole>(candidate.role, ROLE_SET)
      || !ASSIGNABLE_ROLES[actorRole].has(candidate.role)
      || ids.has(candidate.membership_id)
      || (actorRole === "salesperson"
        && candidate.membership_id !== actorMembershipId)) {
      throw new TaskQueryError();
    }
    ids.add(candidate.membership_id);
    rows.push({
      membershipId: candidate.membership_id,
      displayName: candidate.display_name,
      role: candidate.role,
    });
  }
  return rows;
}

export class TaskQueryError extends Error {
  constructor() {
    super("Tasks could not be loaded.");
    this.name = "TaskQueryError";
  }
}

type RpcContext = {
  organizationId: string;
  membership: { id: string; role: string };
  supabase: {
    rpc: (
      name: string,
      parameters: Record<string, unknown>,
    ) => Promise<{ data: unknown; error: unknown }>;
  };
};

async function trustedContext(): Promise<RpcContext> {
  const { getCurrentContext } = await import("@/lib/auth");
  const context = await getCurrentContext();
  if (!isUuid(context.organizationId)
    || !isUuid(context.membership?.id)
    || !ROLE_SET.has(context.membership?.role as TaskInternalRole)) {
    throw new TaskQueryError();
  }
  return context as unknown as RpcContext;
}

export async function loadTasks(
  scope: TaskScope = "active",
  limit = 100,
): Promise<Task[]> {
  if (!SCOPE_SET.has(scope)
    || !Number.isInteger(limit)
    || limit < 1
    || limit > 200) throw new TaskQueryError();

  const context = await trustedContext();
  const result = await context.supabase.rpc("get_secure_tasks", {
    p_org_id: context.organizationId,
    p_scope: scope,
    p_limit: limit,
  });
  if (result.error) throw new TaskQueryError();
  return validateTaskRows(
    result.data,
    context.membership.role as TaskInternalRole,
    scope,
    limit,
  );
}

export async function loadTaskAssignableMembers(
  taskId: string,
): Promise<TaskAssignableMember[]> {
  if (!isUuid(taskId)) throw new TaskQueryError();
  const context = await trustedContext();
  const result = await context.supabase.rpc("get_task_assignable_members", {
    p_org_id: context.organizationId,
    p_task_id: taskId,
  });
  if (result.error) throw new TaskQueryError();
  return validateAssignableRows(
    result.data,
    context.membership.role as TaskInternalRole,
    context.membership.id,
  );
}

export async function loadTaskAssignableMembersForCreation(): Promise<
  TaskAssignableMember[]
> {
  const context = await trustedContext();
  const result = await context.supabase.rpc(
    "get_task_assignable_members_for_creation",
    { p_org_id: context.organizationId },
  );
  if (result.error) throw new TaskQueryError();
  return validateAssignableRows(
    result.data,
    context.membership.role as TaskInternalRole,
    context.membership.id,
  );
}

import "server-only";

export const TASK_HISTORY_EVENT_TYPES = [
  "created",
  "started",
  "returned_to_open",
  "completed",
  "canceled",
  "reassigned",
  "due_date_changed",
  "priority_changed",
  "details_updated",
  "relation_changed",
] as const;

export type TaskHistoryEventType = (typeof TASK_HISTORY_EVENT_TYPES)[number];
export type TaskHistoryEvent = {
  eventType: TaskHistoryEventType;
  actorDisplayName: string;
  occurredAt: string;
  summaryText: string;
  fieldName: "assignee" | "due_date" | "priority" | "details" | "relation" | null;
  previousDisplayValue: string | null;
  newDisplayValue: string | null;
};

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
const OFFSET_TIMESTAMP = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?(?:Z|[+-]\d{2}:\d{2})$/;
const UUID_IN_TEXT = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/i;
const UNSAFE_TEXT = /[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f<>]/;
const INTERNAL_TOKEN = /(?:sqlstate|organization_id|membership_id|profile_id|user_id|receipt_id|operation_id|event_id|attention_key|evidence_id|allocation_id|previous_values|new_values)/i;
const ROW_KEYS = [
  "event_type", "actor_display_name", "occurred_at", "summary_text",
  "field_name", "previous_display_value", "new_display_value",
] as const;
const EVENT_SET = new Set<string>(TASK_HISTORY_EVENT_TYPES);
const ROLE_SET = new Set([
  "owner", "administrator", "sales_manager", "salesperson", "designer", "finance",
]);
const FIELD_BY_EVENT: Record<TaskHistoryEventType, TaskHistoryEvent["fieldName"]> = {
  created: null,
  started: null,
  returned_to_open: null,
  completed: null,
  canceled: null,
  reassigned: "assignee",
  due_date_changed: "due_date",
  priority_changed: "priority",
  details_updated: "details",
  relation_changed: "relation",
};
const EXACT_SUMMARIES: Partial<Record<TaskHistoryEventType, readonly string[]>> = {
  created: ["Task created.", "Task created for a service occurrence."],
  started: ["Task moved to In Progress."],
  returned_to_open: ["Task returned to Open."],
  completed: ["Task completed."],
  canceled: ["Task canceled."],
  due_date_changed: ["Task due date updated."],
  priority_changed: ["Task priority updated."],
  details_updated: [
    "Task title updated.",
    "Task description updated.",
    "Task title and description updated.",
  ],
  relation_changed: ["Task relation changed."],
};

function exactRecord(value: unknown): value is Record<string, unknown> {
  if (typeof value !== "object" || value === null || Array.isArray(value)) return false;
  const prototype = Object.getPrototypeOf(value);
  if (prototype !== Object.prototype && prototype !== null) return false;
  const ownKeys = Reflect.ownKeys(value);
  if (ownKeys.length !== ROW_KEYS.length
    || ownKeys.some((key) => typeof key !== "string"
      || !ROW_KEYS.includes(key as (typeof ROW_KEYS)[number]))) return false;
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

function safeText(value: unknown, maximum: number, rejectEmail = false): value is string {
  return typeof value === "string"
    && value.length >= 1
    && value.length <= maximum
    && value.trim() === value
    && value.normalize("NFKC") === value
    && !UNSAFE_TEXT.test(value)
    && !UUID_IN_TEXT.test(value)
    && !INTERNAL_TOKEN.test(value)
    && !(rejectEmail && value.includes("@"));
}

function nullableSafeText(value: unknown): value is string | null {
  return value === null || safeText(value, 500);
}

function timestamp(value: unknown): value is string {
  return typeof value === "string"
    && OFFSET_TIMESTAMP.test(value)
    && Number.isFinite(Date.parse(value));
}

function isUuid(value: unknown): value is string {
  return typeof value === "string" && UUID.test(value);
}

function validateRow(value: unknown): TaskHistoryEvent | null {
  if (!exactRecord(value)
    || typeof value.event_type !== "string"
    || !EVENT_SET.has(value.event_type)
    || !safeText(value.actor_display_name, 160, true)
    || !timestamp(value.occurred_at)
    || !safeText(value.summary_text, 500)
    || !nullableSafeText(value.previous_display_value)
    || !nullableSafeText(value.new_display_value)) return null;

  const eventType = value.event_type as TaskHistoryEventType;
  if (value.field_name !== FIELD_BY_EVENT[eventType]) return null;
  const exactSummaries = EXACT_SUMMARIES[eventType];
  if (exactSummaries && !exactSummaries.includes(value.summary_text)) return null;
  if (eventType === "reassigned"
    && !/^(?:Assigned to .+|Reassigned from .+ to .+|Task unassigned)\.$/.test(value.summary_text)) return null;

  const hasValues = value.previous_display_value !== null
    || value.new_display_value !== null;
  if (["created", "started", "returned_to_open", "completed", "canceled", "details_updated"]
    .includes(eventType) && hasValues) return null;
  if (["reassigned", "due_date_changed", "priority_changed"].includes(eventType)
    && (value.previous_display_value === null || value.new_display_value === null)) return null;

  return {
    eventType,
    actorDisplayName: value.actor_display_name,
    occurredAt: new Date(value.occurred_at).toISOString(),
    summaryText: value.summary_text,
    fieldName: value.field_name as TaskHistoryEvent["fieldName"],
    previousDisplayValue: value.previous_display_value,
    newDisplayValue: value.new_display_value,
  };
}

export class TaskHistoryError extends Error {
  constructor() {
    super("Task history could not be loaded.");
    this.name = "TaskHistoryError";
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
    || !ROLE_SET.has(context.membership?.role)) throw new TaskHistoryError();
  return context as unknown as RpcContext;
}

export async function loadTaskHistory(
  taskId: string,
  limit = 100,
): Promise<TaskHistoryEvent[]> {
  if (!isUuid(taskId)
    || !Number.isInteger(limit)
    || limit < 1
    || limit > 200) throw new TaskHistoryError();

  const context = await trustedContext();
  const result = await context.supabase.rpc("get_task_history", {
    p_org_id: context.organizationId,
    p_task_id: taskId,
    p_limit: limit,
  });
  if (result.error || !Array.isArray(result.data)
    || result.data.length > limit || result.data.length > 200) throw new TaskHistoryError();

  const events: TaskHistoryEvent[] = [];
  for (const candidate of result.data) {
    const event = validateRow(candidate);
    if (!event) throw new TaskHistoryError();
    if (events.length > 0
      && Date.parse(events[events.length - 1].occurredAt) < Date.parse(event.occurredAt)) {
      throw new TaskHistoryError();
    }
    events.push(event);
  }
  return events;
}

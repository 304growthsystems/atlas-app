"use server";

import { getCurrentContext } from "@/lib/auth";

export type TaskActionResult =
  | {
      ok: true;
      message: string;
      replayed: boolean;
      refreshRecommended: true;
    }
  | {
      ok: false;
      message: string;
      refreshRecommended: false;
    };

export type CreateTaskInput = {
  operationId: string;
  title: string;
  description: string | null;
  priority: "normal" | "high" | "urgent";
  assigneeMembershipId: string | null;
  dueAt: string | null;
  relatedEntityType:
    | "campaign"
    | "advertiser"
    | "opportunity"
    | "placement"
    | "artwork_package"
    | "payment_receipt"
    | "production_package"
    | "printer_submission"
    | "client"
    | "client_service"
    | "service_obligation"
    | null;
  relatedEntityId: string | null;
};

export type CreateTaskFromAttentionInput = {
  operationId: string;
  attentionKey: string;
  title: string;
  description: string | null;
  priority: "normal" | "high" | "urgent";
  assigneeMembershipId: string | null;
  dueAt: string | null;
};

export type CreateTaskFromServiceOccurrenceInput = {
  operationId: string;
  occurrenceId: string;
  title: string;
  description: string | null;
  priority: "normal" | "high" | "urgent";
  assigneeMembershipId: string | null;
  dueAt: string | null;
};

export type TaskLifecycleInput = { taskId: string; operationId: string };
export type AssignTaskInput = TaskLifecycleInput & {
  assigneeMembershipId: string | null;
};
export type UpdateTaskDueAtInput = TaskLifecycleInput & { dueAt: string | null };
export type UpdateTaskPriorityInput = TaskLifecycleInput & {
  priority: "normal" | "high" | "urgent";
};
export type UpdateTaskDetailsInput = TaskLifecycleInput & {
  updateTitle: boolean;
  title: string | null;
  updateDescription: boolean;
  description: string | null;
};
export type UpdateTaskRelationInput = TaskLifecycleInput & {
  relatedEntityType: CreateTaskInput["relatedEntityType"];
  relatedEntityId: string | null;
};

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
const OFFSET_TIMESTAMP = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?(?:Z|[+-]\d{2}:\d{2})$/;
const ATTENTION_KEY = /^oa1_[0-9a-f]{64}$/;
const UNSAFE_TEXT = /[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f<>]/;
const PRIORITIES = new Set(["normal", "high", "urgent"]);
const STATUSES = new Set(["open", "in_progress", "completed", "canceled"]);
const RELATION_TYPES = new Set([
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
]);
const RESULT_FIELDS = [
  "task_id",
  "status",
  "priority",
  "assignee_membership_id",
  "due_at",
  "completed_at",
  "canceled_at",
  "updated_at",
  "replayed",
] as const;

function exactRecord(
  value: unknown,
  keys: readonly string[],
): value is Record<string, unknown> {
  if (typeof value !== "object" || value === null || Array.isArray(value)) return false;
  const prototype = Object.getPrototypeOf(value);
  if (prototype !== Object.prototype && prototype !== null) return false;
  const ownKeys = Reflect.ownKeys(value);
  if (ownKeys.length !== keys.length
    || ownKeys.some((key) => typeof key !== "string" || !keys.includes(key))) return false;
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

function uuid(value: unknown): value is string {
  return typeof value === "string" && UUID.test(value);
}

function timestamp(value: unknown): value is string {
  return typeof value === "string"
    && OFFSET_TIMESTAMP.test(value)
    && Number.isFinite(Date.parse(value));
}

function taskText(value: unknown, maximum: number): value is string {
  return typeof value === "string"
    && value.length >= 1
    && value.length <= maximum
    && value.trim() === value
    && value.normalize("NFKC") === value
    && !UNSAFE_TEXT.test(value);
}

function nullableUuid(value: unknown): value is string | null {
  return value === null || uuid(value);
}

function nullableTimestamp(value: unknown): value is string | null {
  return value === null || timestamp(value);
}

function nullableDescription(value: unknown): value is string | null {
  return value === null || taskText(value, 4000);
}

function lifecycleInput(value: unknown): TaskLifecycleInput | null {
  if (!exactRecord(value, ["taskId", "operationId"])
    || !uuid(value.taskId)
    || !uuid(value.operationId)) return null;
  return { taskId: value.taskId, operationId: value.operationId };
}

function createInput(value: unknown): CreateTaskInput | null {
  const keys = [
    "operationId", "title", "description", "priority",
    "assigneeMembershipId", "dueAt", "relatedEntityType", "relatedEntityId",
  ] as const;
  if (!exactRecord(value, keys)
    || !uuid(value.operationId)
    || !taskText(value.title, 200)
    || !nullableDescription(value.description)
    || typeof value.priority !== "string"
    || !PRIORITIES.has(value.priority)
    || !nullableUuid(value.assigneeMembershipId)
    || !nullableTimestamp(value.dueAt)
    || !(value.relatedEntityType === null
      || (typeof value.relatedEntityType === "string"
        && RELATION_TYPES.has(value.relatedEntityType)))
    || !nullableUuid(value.relatedEntityId)
    || ((value.relatedEntityType === null) !== (value.relatedEntityId === null))) return null;
  return value as CreateTaskInput;
}

function attentionInput(value: unknown): CreateTaskFromAttentionInput | null {
  const keys = [
    "operationId", "attentionKey", "title", "description", "priority",
    "assigneeMembershipId", "dueAt",
  ] as const;
  if (!exactRecord(value, keys)
    || !uuid(value.operationId)
    || typeof value.attentionKey !== "string"
    || !ATTENTION_KEY.test(value.attentionKey)
    || !taskText(value.title, 200)
    || !nullableDescription(value.description)
    || typeof value.priority !== "string"
    || !PRIORITIES.has(value.priority)
    || !nullableUuid(value.assigneeMembershipId)
    || !nullableTimestamp(value.dueAt)) return null;
  return value as CreateTaskFromAttentionInput;
}

function serviceOccurrenceInput(
  value: unknown,
): CreateTaskFromServiceOccurrenceInput | null {
  const keys = [
    "operationId", "occurrenceId", "title", "description", "priority",
    "assigneeMembershipId", "dueAt",
  ] as const;
  if (!exactRecord(value, keys)
    || !uuid(value.operationId)
    || !uuid(value.occurrenceId)
    || !taskText(value.title, 200)
    || !nullableDescription(value.description)
    || typeof value.priority !== "string"
    || !PRIORITIES.has(value.priority)
    || !nullableUuid(value.assigneeMembershipId)
    || !nullableTimestamp(value.dueAt)) return null;
  return value as CreateTaskFromServiceOccurrenceInput;
}

function assignmentInput(value: unknown): AssignTaskInput | null {
  if (!exactRecord(value, ["taskId", "operationId", "assigneeMembershipId"])
    || !uuid(value.taskId)
    || !uuid(value.operationId)
    || !nullableUuid(value.assigneeMembershipId)) return null;
  return value as AssignTaskInput;
}

function dueAtInput(value: unknown): UpdateTaskDueAtInput | null {
  if (!exactRecord(value, ["taskId", "operationId", "dueAt"])
    || !uuid(value.taskId)
    || !uuid(value.operationId)
    || !nullableTimestamp(value.dueAt)) return null;
  return value as UpdateTaskDueAtInput;
}

function priorityInput(value: unknown): UpdateTaskPriorityInput | null {
  if (!exactRecord(value, ["taskId", "operationId", "priority"])
    || !uuid(value.taskId)
    || !uuid(value.operationId)
    || typeof value.priority !== "string"
    || !PRIORITIES.has(value.priority)) return null;
  return value as UpdateTaskPriorityInput;
}

function detailsInput(value: unknown): UpdateTaskDetailsInput | null {
  const keys = [
    "taskId", "operationId", "updateTitle", "title",
    "updateDescription", "description",
  ] as const;
  if (!exactRecord(value, keys)
    || !uuid(value.taskId)
    || !uuid(value.operationId)
    || typeof value.updateTitle !== "boolean"
    || typeof value.updateDescription !== "boolean"
    || (!value.updateTitle && !value.updateDescription)
    || (value.updateTitle ? !taskText(value.title, 200) : value.title !== null)
    || (value.updateDescription
      ? !nullableDescription(value.description)
      : value.description !== null)) return null;
  return value as UpdateTaskDetailsInput;
}

function relationInput(value: unknown): UpdateTaskRelationInput | null {
  if (!exactRecord(value, [
    "taskId", "operationId", "relatedEntityType", "relatedEntityId",
  ])
    || !uuid(value.taskId)
    || !uuid(value.operationId)
    || !(value.relatedEntityType === null
      || (typeof value.relatedEntityType === "string"
        && RELATION_TYPES.has(value.relatedEntityType)))
    || !nullableUuid(value.relatedEntityId)
    || ((value.relatedEntityType === null) !== (value.relatedEntityId === null))) return null;
  return value as UpdateTaskRelationInput;
}

function failure(message: string): TaskActionResult {
  return { ok: false, message, refreshRecommended: false };
}

const ERROR_CODES = {
  AUTH_REQUIRED: "28000",
  NOT_AUTHORIZED: "42501",
  TASK_NOT_FOUND: "22023",
  TASK_INVALID_INPUT: "22023",
  TASK_ASSIGNEE_INVALID: "22023",
  TASK_RELATION_INVALID: "22023",
  TASK_INVALID_TRANSITION: "55000",
  TASK_TERMINAL: "55000",
  TASK_ATTENTION_NOT_AVAILABLE: "55000",
  TASK_ATTENTION_ALREADY_ACTIVE: "55000",
  TASK_SERVICE_OCCURRENCE_NOT_AVAILABLE: "22023",
  TASK_SERVICE_OCCURRENCE_NOT_OPEN: "55000",
  TASK_SERVICE_OCCURRENCE_ALREADY_ACTIVE: "55000",
  TASK_SERVICE_OCCURRENCE_RELATION_IMMUTABLE: "55000",
  TASK_OPERATION_CONFLICT: "55000",
  TASK_NO_CHANGE: "55000",
  TASK_CONCURRENT_STATE_CHANGE: "40001",
} as const;

type ErrorToken = keyof typeof ERROR_CODES;

function errorToken(error: unknown): ErrorToken | null {
  if (typeof error !== "object" || error === null || Array.isArray(error)) return null;
  const descriptors = Object.getOwnPropertyDescriptors(error);
  const code = descriptors.code;
  const message = descriptors.message;
  if (!code || !message
    || !Object.hasOwn(code, "value")
    || !Object.hasOwn(message, "value")
    || typeof code.value !== "string"
    || typeof message.value !== "string") return null;
  const token = message.value.trim();
  if (!Object.hasOwn(ERROR_CODES, token)) return null;
  const accepted = token as ErrorToken;
  return code.value === ERROR_CODES[accepted] ? accepted : null;
}

function mapError(error: unknown): TaskActionResult {
  const token = errorToken(error);
  if (token === "AUTH_REQUIRED" || token === "NOT_AUTHORIZED") {
    return failure("You are not authorized to manage this task.");
  }
  if (token === "TASK_NOT_FOUND") return failure("The task is no longer available.");
  if (token === "TASK_INVALID_INPUT") return failure("Review the task details.");
  if (token === "TASK_INVALID_TRANSITION") {
    return failure("The task can no longer make that transition.");
  }
  if (token === "TASK_TERMINAL") {
    return failure("This task is already completed or canceled.");
  }
  if (token === "TASK_ASSIGNEE_INVALID") {
    return failure("The selected assignee is not available.");
  }
  if (token === "TASK_RELATION_INVALID") {
    return failure("The selected related record is not available.");
  }
  if (token === "TASK_ATTENTION_NOT_AVAILABLE") {
    return failure("This attention item is no longer available.");
  }
  if (token === "TASK_ATTENTION_ALREADY_ACTIVE") {
    return failure("An active task already exists for this attention item.");
  }
  if (token === "TASK_SERVICE_OCCURRENCE_NOT_AVAILABLE") {
    return failure("This service occurrence is no longer available.");
  }
  if (token === "TASK_SERVICE_OCCURRENCE_NOT_OPEN") {
    return failure("Only an open service occurrence can be handed off.");
  }
  if (token === "TASK_SERVICE_OCCURRENCE_ALREADY_ACTIVE") {
    return failure("An active task already exists for this service occurrence.");
  }
  if (token === "TASK_SERVICE_OCCURRENCE_RELATION_IMMUTABLE") {
    return failure("A service occurrence task keeps its original relation.");
  }
  if (token === "TASK_OPERATION_CONFLICT") {
    return failure("This operation ID was already used for a different task request.");
  }
  if (token === "TASK_NO_CHANGE") return failure("No task changes were detected.");
  if (token === "TASK_CONCURRENT_STATE_CHANGE") {
    return failure("The task changed before this request completed. Refresh and try again.");
  }
  return failure("The task could not be updated.");
}

function parseResult(data: unknown): { replayed: boolean } | null {
  if (!Array.isArray(data) || data.length !== 1) return null;
  const row = data[0];
  if (!exactRecord(row, RESULT_FIELDS)
    || !uuid(row.task_id)
    || typeof row.status !== "string"
    || !STATUSES.has(row.status)
    || typeof row.priority !== "string"
    || !PRIORITIES.has(row.priority)
    || !nullableUuid(row.assignee_membership_id)
    || !nullableTimestamp(row.due_at)
    || !nullableTimestamp(row.completed_at)
    || !nullableTimestamp(row.canceled_at)
    || !timestamp(row.updated_at)
    || typeof row.replayed !== "boolean") return null;
  if ((row.status === "open" || row.status === "in_progress")
      && (row.completed_at !== null || row.canceled_at !== null)) return null;
  if (row.status === "completed"
      && (row.completed_at === null || row.canceled_at !== null)) return null;
  if (row.status === "canceled"
      && (row.canceled_at === null || row.completed_at !== null)) return null;
  return { replayed: row.replayed };
}

type RpcParameters = Record<string, unknown>;

async function runTaskCommand(
  rpcName: string,
  parameters: (organizationId: string) => RpcParameters,
  successMessage: string,
): Promise<TaskActionResult> {
  try {
    const { supabase, organizationId } = await getCurrentContext();
    const { data, error } = await (supabase as unknown as {
      rpc: (
        name: string,
        parameters: RpcParameters,
      ) => Promise<{ data: unknown; error: unknown }>;
    }).rpc(rpcName, parameters(organizationId));
    if (error) return mapError(error);
    const result = parseResult(data);
    if (!result) return failure("The task changed, but its authoritative result was unavailable.");
    return {
      ok: true,
      message: successMessage,
      replayed: result.replayed,
      refreshRecommended: true,
    };
  } catch (error) {
    return mapError(error);
  }
}

export async function createTask(input: unknown): Promise<TaskActionResult> {
  const parsed = createInput(input);
  if (!parsed) return failure("Review the task details.");
  return runTaskCommand("create_task", (organizationId) => ({
    p_org_id: organizationId,
    p_operation_id: parsed.operationId,
    p_title: parsed.title,
    p_description: parsed.description,
    p_priority: parsed.priority,
    p_assignee_membership_id: parsed.assigneeMembershipId,
    p_due_at: parsed.dueAt,
    p_related_entity_type: parsed.relatedEntityType,
    p_related_entity_id: parsed.relatedEntityId,
  }), "Task created.");
}

export async function createTaskFromAttention(input: unknown): Promise<TaskActionResult> {
  const parsed = attentionInput(input);
  if (!parsed) return failure("Review the task details.");
  return runTaskCommand("create_task_from_attention", (organizationId) => ({
    p_org_id: organizationId,
    p_operation_id: parsed.operationId,
    p_attention_key: parsed.attentionKey,
    p_title: parsed.title,
    p_description: parsed.description,
    p_priority: parsed.priority,
    p_assignee_membership_id: parsed.assigneeMembershipId,
    p_due_at: parsed.dueAt,
  }), "Task created from attention.");
}

export async function createTaskFromServiceOccurrence(
  input: unknown,
): Promise<TaskActionResult> {
  const parsed = serviceOccurrenceInput(input);
  if (!parsed) return failure("Review the task details.");
  return runTaskCommand("create_task_from_service_occurrence", (organizationId) => ({
    p_org_id: organizationId,
    p_operation_id: parsed.operationId,
    p_service_obligation_occurrence_id: parsed.occurrenceId,
    p_title: parsed.title,
    p_description: parsed.description,
    p_priority: parsed.priority,
    p_assignee_membership_id: parsed.assigneeMembershipId,
    p_due_at: parsed.dueAt,
  }), "Task created from service occurrence.");
}

async function lifecycleAction(
  input: unknown,
  rpcName: string,
  message: string,
): Promise<TaskActionResult> {
  const parsed = lifecycleInput(input);
  if (!parsed) return failure("The task request is invalid.");
  return runTaskCommand(rpcName, (organizationId) => ({
    p_org_id: organizationId,
    p_task_id: parsed.taskId,
    p_operation_id: parsed.operationId,
  }), message);
}

export async function startTask(input: unknown): Promise<TaskActionResult> {
  return lifecycleAction(input, "start_task", "Task started.");
}

export async function returnTaskToOpen(input: unknown): Promise<TaskActionResult> {
  return lifecycleAction(input, "return_task_to_open", "Task returned to open.");
}

export async function completeTask(input: unknown): Promise<TaskActionResult> {
  return lifecycleAction(input, "complete_task", "Task completed.");
}

export async function cancelTask(input: unknown): Promise<TaskActionResult> {
  return lifecycleAction(input, "cancel_task", "Task canceled.");
}

export async function assignTask(input: unknown): Promise<TaskActionResult> {
  const parsed = assignmentInput(input);
  if (!parsed) return failure("The task assignment is invalid.");
  return runTaskCommand("assign_task", (organizationId) => ({
    p_org_id: organizationId,
    p_task_id: parsed.taskId,
    p_operation_id: parsed.operationId,
    p_assignee_membership_id: parsed.assigneeMembershipId,
  }), "Task assignment updated.");
}

export async function updateTaskDueAt(input: unknown): Promise<TaskActionResult> {
  const parsed = dueAtInput(input);
  if (!parsed) return failure("The task due date is invalid.");
  return runTaskCommand("update_task_due_at", (organizationId) => ({
    p_org_id: organizationId,
    p_task_id: parsed.taskId,
    p_operation_id: parsed.operationId,
    p_due_at: parsed.dueAt,
  }), "Task due date updated.");
}

export async function updateTaskPriority(input: unknown): Promise<TaskActionResult> {
  const parsed = priorityInput(input);
  if (!parsed) return failure("The task priority is invalid.");
  return runTaskCommand("update_task_priority", (organizationId) => ({
    p_org_id: organizationId,
    p_task_id: parsed.taskId,
    p_operation_id: parsed.operationId,
    p_priority: parsed.priority,
  }), "Task priority updated.");
}

export async function updateTaskDetails(input: unknown): Promise<TaskActionResult> {
  const parsed = detailsInput(input);
  if (!parsed) return failure("The task details are invalid.");
  return runTaskCommand("update_task_details", (organizationId) => ({
    p_org_id: organizationId,
    p_task_id: parsed.taskId,
    p_operation_id: parsed.operationId,
    p_update_title: parsed.updateTitle,
    p_title: parsed.title,
    p_update_description: parsed.updateDescription,
    p_description: parsed.description,
  }), "Task details updated.");
}

export async function updateTaskRelation(input: unknown): Promise<TaskActionResult> {
  const parsed = relationInput(input);
  if (!parsed) return failure("The task relation is invalid.");
  return runTaskCommand("update_task_relation", (organizationId) => ({
    p_org_id: organizationId,
    p_task_id: parsed.taskId,
    p_operation_id: parsed.operationId,
    p_related_entity_type: parsed.relatedEntityType,
    p_related_entity_id: parsed.relatedEntityId,
  }), "Task relation updated.");
}

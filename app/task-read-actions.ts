"use server";

import {
  loadTaskRelationOptions,
  TASK_RELATION_TYPES,
  type TaskRelationOption,
  type TaskRelationType,
} from "@/lib/task-relation-options";
import { loadTaskHistory, type TaskHistoryEvent } from "@/lib/task-history";
import {
  loadServiceOccurrenceTaskAssignees,
  type ServiceOccurrenceTaskAssignee,
} from "@/lib/service-occurrence-task-assignees";

export type TaskRelationOptionsActionResult =
  | { ok: true; options: TaskRelationOption[] }
  | { ok: false; message: string };

export type TaskHistoryActionResult =
  | { ok: true; events: TaskHistoryEvent[] }
  | { ok: false; message: string };

export type ServiceOccurrenceTaskAssigneesActionResult =
  | { ok: true; assignees: ServiceOccurrenceTaskAssignee[] }
  | { ok: false; message: string };

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
const TYPE_SET = new Set<string>(TASK_RELATION_TYPES);

function exactInput(
  value: unknown,
  key: "relationType" | "taskId" | "occurrenceId",
): value is Record<typeof key, unknown> {
  if (typeof value !== "object" || value === null || Array.isArray(value)) return false;
  const prototype = Object.getPrototypeOf(value);
  if (prototype !== Object.prototype && prototype !== null) return false;
  const keys = Reflect.ownKeys(value);
  if (keys.length !== 1 || keys[0] !== key) return false;
  const descriptor = Object.getOwnPropertyDescriptor(value, key);
  return descriptor !== undefined
    && Object.hasOwn(descriptor, "value")
    && descriptor.enumerable === true
    && descriptor.get === undefined
    && descriptor.set === undefined;
}

export async function loadServiceOccurrenceTaskAssigneesAction(
  input: unknown,
): Promise<ServiceOccurrenceTaskAssigneesActionResult> {
  if (!exactInput(input, "occurrenceId")
    || typeof input.occurrenceId !== "string"
    || !UUID.test(input.occurrenceId)) {
    return { ok: false, message: "Task assignees could not be loaded." };
  }
  try {
    const assignees = await loadServiceOccurrenceTaskAssignees(input.occurrenceId);
    return { ok: true, assignees };
  } catch {
    return { ok: false, message: "Task assignees could not be loaded." };
  }
}

export async function loadTaskRelationOptionsAction(
  input: unknown,
): Promise<TaskRelationOptionsActionResult> {
  if (!exactInput(input, "relationType")
    || typeof input.relationType !== "string"
    || !TYPE_SET.has(input.relationType)) {
    return { ok: false, message: "The relation type is invalid." };
  }
  try {
    const options = await loadTaskRelationOptions(input.relationType as TaskRelationType);
    return { ok: true, options };
  } catch {
    return { ok: false, message: "Relation options could not be loaded." };
  }
}

export async function loadTaskHistoryAction(
  input: unknown,
): Promise<TaskHistoryActionResult> {
  if (!exactInput(input, "taskId")
    || typeof input.taskId !== "string"
    || !UUID.test(input.taskId)) {
    return { ok: false, message: "Task history could not be loaded." };
  }
  try {
    const events = await loadTaskHistory(input.taskId);
    return { ok: true, events };
  } catch {
    return { ok: false, message: "Task history could not be loaded." };
  }
}

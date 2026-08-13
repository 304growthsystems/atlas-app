import "server-only";

import { z } from "zod";

import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError, requireQueryArrayData } from "@/lib/query";
import {
  hasExactOwnDataKeys,
  isCanonicalIsoTimestamp,
  isCanonicalUuid,
} from "@/lib/validation";

export type ServiceOccurrenceStatus = "open" | "satisfied" | "waived";
export type ServiceOccurrenceScope = ServiceOccurrenceStatus | "all";
export type ServiceOccurrenceCommandName =
  | "materialize_service_obligation_occurrences"
  | "satisfy_service_obligation_occurrence"
  | "waive_service_obligation_occurrence";
export type ServiceOccurrenceCommandFailure =
  | "NOT_AUTHORIZED"
  | "SERVICE_OCCURRENCE_NOT_FOUND"
  | "SERVICE_OCCURRENCE_INVALID_INPUT"
  | "SERVICE_OCCURRENCE_INVALID_STATE"
  | "SERVICE_OCCURRENCE_OPERATION_CONFLICT"
  | "ORGANIZATION_TIMEZONE_INVALID"
  | "SERVICE_OCCURRENCE_COMMAND_FAILED";

export type ServiceOccurrenceRow = {
  serviceObligationOccurrenceId: string;
  obligationCode: string;
  obligationTitle: string;
  scheduledOn: string;
  status: ServiceOccurrenceStatus;
  isOverdue: boolean;
  satisfiedAt: string | null;
  waivedAt: string | null;
  resolutionSummary: string | null;
  createdAt: string;
  canSatisfy: boolean;
  canWaive: boolean;
  hasActiveTaskHandoff: boolean;
  activeHandoffTaskId: string | null;
  activeHandoffTaskStatus: "open" | "in_progress" | null;
  activeHandoffTaskTitle: string | null;
  activeHandoffAssigneeDisplayName: string | null;
};

export type ServiceOccurrenceMaterializationResult = {
  createdOccurrenceIds: string[];
  createdCount: number;
  hasMore: boolean;
  replayed: boolean;
};

export type ServiceOccurrenceResolutionResult = {
  serviceObligationOccurrenceId: string;
  status: "satisfied" | "waived";
  satisfiedAt: string | null;
  waivedAt: string | null;
  resolutionSummary: string;
  replayed: boolean;
};

type RpcClient = {
  rpc: (name: string, args: Record<string, unknown>) => PromiseLike<{
    data: unknown;
    error: unknown;
  }>;
};

const ROW_KEYS = [
  "service_obligation_occurrence_id", "obligation_code", "obligation_title",
  "scheduled_on", "status", "is_overdue", "satisfied_at", "waived_at",
  "resolution_summary", "created_at", "can_satisfy", "can_waive",
  "has_active_task_handoff", "active_handoff_task_id",
  "active_handoff_task_status", "active_handoff_task_title",
  "active_handoff_assignee_display_name",
] as const;
const MATERIALIZATION_KEYS = [
  "created_occurrence_ids", "created_count", "has_more", "replayed",
] as const;
const RESOLUTION_KEYS = [
  "service_obligation_occurrence_id", "status", "satisfied_at", "waived_at",
  "resolution_summary", "replayed",
] as const;
const STATUSES = new Set<ServiceOccurrenceStatus>([
  "open", "satisfied", "waived",
]);
const SCOPES = new Set<ServiceOccurrenceScope>([
  "open", "satisfied", "waived", "all",
]);
const CODE_PATTERN = /^[a-z][a-z0-9_]{0,63}$/;
const UNSAFE_TEXT_PATTERN = /[<>\u0000-\u001f\u007f-\u009f]/u;
const DATE = z.iso.date();
const ACTIVE_TASK_STATUSES = new Set(["open", "in_progress"]);
const UUID_IN_TEXT = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/i;
const INTERNAL_TOKEN = /(?:sqlstate|organization_id|membership_id|profile_id|user_id|operation_id|event_id|evidence_id)/i;

function exactEnumerableDataObject(
  value: unknown,
  keys: readonly string[],
): value is Record<string, unknown> {
  if (!hasExactOwnDataKeys(value, keys)) return false;
  const descriptors = Object.getOwnPropertyDescriptors(value);
  return keys.every((key) => descriptors[key]?.enumerable === true);
}

function safeCanonicalText(value: unknown, maximum: number): value is string {
  return typeof value === "string"
    && value === value.normalize("NFKC").trim()
    && [...value].length >= 1
    && [...value].length <= maximum
    && !UNSAFE_TEXT_PATTERN.test(value);
}

function validNullableTimestamp(value: unknown): value is string | null {
  return value === null || isCanonicalIsoTimestamp(value);
}

function safeAssigneeDisplayName(value: unknown): value is string {
  return safeCanonicalText(value, 200)
    && !UUID_IN_TEXT.test(value)
    && !INTERNAL_TOKEN.test(value)
    && !value.includes("@");
}

function rowFromDatabase(value: unknown): ServiceOccurrenceRow {
  if (!exactEnumerableDataObject(value, ROW_KEYS)
    || !isCanonicalUuid(value.service_obligation_occurrence_id)
    || typeof value.obligation_code !== "string"
    || !CODE_PATTERN.test(value.obligation_code)
    || !safeCanonicalText(value.obligation_title, 160)
    || typeof value.scheduled_on !== "string"
    || !DATE.safeParse(value.scheduled_on).success
    || typeof value.status !== "string"
    || !STATUSES.has(value.status as ServiceOccurrenceStatus)
    || typeof value.is_overdue !== "boolean"
    || !validNullableTimestamp(value.satisfied_at)
    || !validNullableTimestamp(value.waived_at)
    || !(value.resolution_summary === null
      || safeCanonicalText(value.resolution_summary, 1000))
    || !isCanonicalIsoTimestamp(value.created_at)
    || typeof value.can_satisfy !== "boolean"
    || typeof value.can_waive !== "boolean"
    || typeof value.has_active_task_handoff !== "boolean"
    || value.can_satisfy !== value.can_waive
    || (value.status === "open" && (
      value.satisfied_at !== null || value.waived_at !== null
      || value.resolution_summary !== null
    ))
    || (value.status === "satisfied" && (
      value.satisfied_at === null || value.waived_at !== null
      || value.is_overdue || value.can_satisfy
    ))
    || (value.status === "waived" && (
      value.satisfied_at !== null || value.waived_at === null
      || value.is_overdue || value.can_satisfy
    ))
    || (value.status !== "open" && value.is_overdue)
    || (value.has_active_task_handoff ? (
      !isCanonicalUuid(value.active_handoff_task_id)
      || typeof value.active_handoff_task_status !== "string"
      || !ACTIVE_TASK_STATUSES.has(value.active_handoff_task_status)
      || !safeCanonicalText(value.active_handoff_task_title, 200)
      || !(value.active_handoff_assignee_display_name === null
        || safeAssigneeDisplayName(
          value.active_handoff_assignee_display_name,
        ))
    ) : (
      value.active_handoff_task_id !== null
      || value.active_handoff_task_status !== null
      || value.active_handoff_task_title !== null
      || value.active_handoff_assignee_display_name !== null
    ))) {
    throw new ApplicationQueryError("service obligation occurrences");
  }
  return {
    serviceObligationOccurrenceId:
      value.service_obligation_occurrence_id as string,
    obligationCode: value.obligation_code,
    obligationTitle: value.obligation_title as string,
    scheduledOn: value.scheduled_on,
    status: value.status as ServiceOccurrenceStatus,
    isOverdue: value.is_overdue,
    satisfiedAt: value.satisfied_at,
    waivedAt: value.waived_at,
    resolutionSummary: value.resolution_summary as string | null,
    createdAt: value.created_at,
    canSatisfy: value.can_satisfy,
    canWaive: value.can_waive,
    hasActiveTaskHandoff: value.has_active_task_handoff,
    activeHandoffTaskId: value.active_handoff_task_id as string | null,
    activeHandoffTaskStatus: value.active_handoff_task_status as
      | "open" | "in_progress" | null,
    activeHandoffTaskTitle: value.active_handoff_task_title as string | null,
    activeHandoffAssigneeDisplayName:
      value.active_handoff_assignee_display_name as string | null,
  };
}

function compareRows(left: ServiceOccurrenceRow, right: ServiceOccurrenceRow) {
  const leftOpen = left.status === "open" ? 0 : 1;
  const rightOpen = right.status === "open" ? 0 : 1;
  if (leftOpen !== rightOpen) return leftOpen - rightOpen;
  if (left.status === "open" && right.status === "open") {
    if (left.isOverdue !== right.isOverdue) return left.isOverdue ? -1 : 1;
    const scheduled = left.scheduledOn.localeCompare(right.scheduledOn);
    if (scheduled !== 0) return scheduled;
  } else {
    const leftTerminal = left.satisfiedAt ?? left.waivedAt ?? "";
    const rightTerminal = right.satisfiedAt ?? right.waivedAt ?? "";
    const terminal = rightTerminal.localeCompare(leftTerminal);
    if (terminal !== 0) return terminal;
    const scheduled = left.scheduledOn.localeCompare(right.scheduledOn);
    if (scheduled !== 0) return scheduled;
  }
  return left.serviceObligationOccurrenceId.localeCompare(
    right.serviceObligationOccurrenceId,
  );
}

export async function loadServiceObligationOccurrences(
  serviceObligationId: string,
  scope: ServiceOccurrenceScope = "open",
  limit = 100,
): Promise<ServiceOccurrenceRow[]> {
  if (!isCanonicalUuid(serviceObligationId)
    || !SCOPES.has(scope)
    || !Number.isSafeInteger(limit)
    || limit < 1 || limit > 200) {
    throw new ApplicationQueryError("service obligation occurrences");
  }
  const { supabase, organizationId } = await getCurrentContext();
  const rawRows = requireQueryArrayData(
    "service obligation occurrences",
    await (supabase as unknown as RpcClient).rpc(
      "get_service_obligation_occurrences",
      {
        p_org_id: organizationId,
        p_service_obligation_id: serviceObligationId,
        p_scope: scope,
        p_limit: limit,
      },
    ),
    limit,
  );
  const rows = rawRows.map(rowFromDatabase);
  for (let index = 1; index < rows.length; index += 1) {
    if (compareRows(rows[index - 1], rows[index]) > 0) {
      throw new ApplicationQueryError("service obligation occurrences");
    }
  }
  return rows;
}

export function serviceOccurrenceCommandFailure(
  error: unknown,
): ServiceOccurrenceCommandFailure {
  const message = typeof error === "object" && error !== null
    && "message" in error ? String(error.message) : "";
  for (const token of [
    "SERVICE_OCCURRENCE_OPERATION_CONFLICT",
    "SERVICE_OCCURRENCE_INVALID_STATE",
    "SERVICE_OCCURRENCE_INVALID_INPUT",
    "SERVICE_OCCURRENCE_NOT_FOUND",
    "ORGANIZATION_TIMEZONE_INVALID",
    "NOT_AUTHORIZED",
  ] as const) {
    if (message.includes(token)) return token;
  }
  return "SERVICE_OCCURRENCE_COMMAND_FAILED";
}

function materializationResult(
  value: unknown,
  limit: number,
): ServiceOccurrenceMaterializationResult {
  if (!exactEnumerableDataObject(value, MATERIALIZATION_KEYS)
    || !Array.isArray(value.created_occurrence_ids)
    || value.created_occurrence_ids.some((id) => !isCanonicalUuid(id))
    || new Set(value.created_occurrence_ids).size
      !== value.created_occurrence_ids.length
    || !Number.isSafeInteger(value.created_count)
    || (value.created_count as number) < 0
    || (value.created_count as number) > limit
    || value.created_count !== value.created_occurrence_ids.length
    || typeof value.has_more !== "boolean"
    || typeof value.replayed !== "boolean") {
    throw new ApplicationQueryError("service occurrence materialization");
  }
  return {
    createdOccurrenceIds: value.created_occurrence_ids,
    createdCount: value.created_count as number,
    hasMore: value.has_more,
    replayed: value.replayed,
  };
}

function resolutionResult(value: unknown): ServiceOccurrenceResolutionResult {
  if (!exactEnumerableDataObject(value, RESOLUTION_KEYS)
    || !isCanonicalUuid(value.service_obligation_occurrence_id)
    || !safeCanonicalText(value.resolution_summary, 1000)
    || typeof value.replayed !== "boolean"
    || (value.status !== "satisfied" && value.status !== "waived")
    || !validNullableTimestamp(value.satisfied_at)
    || !validNullableTimestamp(value.waived_at)
    || (value.status === "satisfied"
      && (value.satisfied_at === null || value.waived_at !== null))
    || (value.status === "waived"
      && (value.satisfied_at !== null || value.waived_at === null))) {
    throw new ApplicationQueryError("service occurrence resolution");
  }
  return {
    serviceObligationOccurrenceId:
      value.service_obligation_occurrence_id as string,
    status: value.status,
    satisfiedAt: value.satisfied_at,
    waivedAt: value.waived_at,
    resolutionSummary: value.resolution_summary,
    replayed: value.replayed,
  };
}

export async function executeServiceOccurrenceMaterialization(
  args: Record<string, unknown>,
  limit: number,
): Promise<ServiceOccurrenceMaterializationResult> {
  const { supabase, organizationId } = await getCurrentContext();
  const result = await (supabase as unknown as RpcClient).rpc(
    "materialize_service_obligation_occurrences",
    { p_org_id: organizationId, ...args },
  );
  if (result.error) throw result.error;
  if (!Array.isArray(result.data) || result.data.length !== 1) {
    throw new ApplicationQueryError("service occurrence materialization");
  }
  return materializationResult(result.data[0], limit);
}

export async function executeServiceOccurrenceResolution(
  rpcName:
    | "satisfy_service_obligation_occurrence"
    | "waive_service_obligation_occurrence",
  args: Record<string, unknown>,
): Promise<ServiceOccurrenceResolutionResult> {
  const { supabase, organizationId } = await getCurrentContext();
  const result = await (supabase as unknown as RpcClient).rpc(rpcName, {
    p_org_id: organizationId,
    ...args,
  });
  if (result.error) throw result.error;
  if (!Array.isArray(result.data) || result.data.length !== 1) {
    throw new ApplicationQueryError("service occurrence resolution");
  }
  return resolutionResult(result.data[0]);
}

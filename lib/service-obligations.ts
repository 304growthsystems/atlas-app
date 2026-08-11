import "server-only";

import { z } from "zod";

import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError, requireQueryArrayData } from "@/lib/query";
import {
  hasExactOwnDataKeys,
  isCanonicalIsoTimestamp,
  isCanonicalUuid,
} from "@/lib/validation";

export type ServiceObligationStatus = "draft" | "active" | "retired";
export type ServiceObligationScheduleType = "one_time" | "weekly" | "monthly";
export type ServiceObligationScope = "current" | "retired" | "all";
export type ServiceObligationCommandName =
  | "create_service_obligation"
  | "update_service_obligation"
  | "activate_service_obligation"
  | "retire_service_obligation";
export type ServiceObligationCommandFailure =
  | "NOT_AUTHORIZED"
  | "SERVICE_OBLIGATION_NOT_FOUND"
  | "SERVICE_OBLIGATION_INVALID_INPUT"
  | "SERVICE_OBLIGATION_CODE_CONFLICT"
  | "SERVICE_OBLIGATION_OPERATION_CONFLICT"
  | "SERVICE_OBLIGATION_PARENT_INVALID_STATE"
  | "SERVICE_OBLIGATION_INVALID_STATE"
  | "SERVICE_OBLIGATION_SCHEDULE_IMMUTABLE"
  | "SERVICE_OBLIGATION_NO_CHANGE"
  | "ORGANIZATION_TIMEZONE_INVALID"
  | "SERVICE_OBLIGATION_COMMAND_FAILED";

export type ServiceObligationRow = {
  serviceObligationId: string;
  code: string;
  title: string;
  description: string | null;
  status: ServiceObligationStatus;
  scheduleType: ServiceObligationScheduleType;
  anchorOn: string;
  nextDueOn: string | null;
  createdAt: string;
  updatedAt: string;
  canEdit: boolean;
  canActivate: boolean;
  canRetire: boolean;
};

export type ServiceObligationCommandResult = Omit<
  ServiceObligationRow,
  "nextDueOn" | "canEdit" | "canActivate" | "canRetire"
> & { replayed: boolean };

type RpcClient = {
  rpc: (name: string, args: Record<string, unknown>) => PromiseLike<{
    data: unknown;
    error: unknown;
  }>;
};

const ROW_KEYS = [
  "service_obligation_id", "code", "title", "description", "status",
  "schedule_type", "anchor_on", "next_due_on", "created_at", "updated_at",
  "can_edit", "can_activate", "can_retire",
] as const;
const COMMAND_KEYS = [
  "service_obligation_id", "code", "title", "description", "status",
  "schedule_type", "anchor_on", "created_at", "updated_at", "replayed",
] as const;
const STATUSES = new Set<ServiceObligationStatus>([
  "draft", "active", "retired",
]);
const SCHEDULE_TYPES = new Set<ServiceObligationScheduleType>([
  "one_time", "weekly", "monthly",
]);
const SCOPES = new Set<ServiceObligationScope>([
  "current", "retired", "all",
]);
const CODE_PATTERN = /^[a-z][a-z0-9_]{0,63}$/;
const UNSAFE_TEXT_PATTERN = /[<>\u0000-\u001f\u007f-\u009f]/u;
const DATE = z.iso.date();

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

function validDate(value: unknown): value is string {
  return typeof value === "string" && DATE.safeParse(value).success;
}

function validStatus(value: unknown): value is ServiceObligationStatus {
  return typeof value === "string"
    && STATUSES.has(value as ServiceObligationStatus);
}

function validScheduleType(
  value: unknown,
): value is ServiceObligationScheduleType {
  return typeof value === "string"
    && SCHEDULE_TYPES.has(value as ServiceObligationScheduleType);
}

function validateCore(value: Record<string, unknown>): boolean {
  return isCanonicalUuid(value.service_obligation_id)
    && typeof value.code === "string" && CODE_PATTERN.test(value.code)
    && safeCanonicalText(value.title, 160)
    && (value.description === null
      || safeCanonicalText(value.description, 1000))
    && validStatus(value.status)
    && validScheduleType(value.schedule_type)
    && validDate(value.anchor_on)
    && isCanonicalIsoTimestamp(value.created_at)
    && isCanonicalIsoTimestamp(value.updated_at);
}

function rowFromDatabase(value: unknown): ServiceObligationRow {
  if (!exactEnumerableDataObject(value, ROW_KEYS)
    || !validateCore(value)
    || !(value.next_due_on === null || validDate(value.next_due_on))
    || typeof value.can_edit !== "boolean"
    || typeof value.can_activate !== "boolean"
    || typeof value.can_retire !== "boolean"
    || (value.status === "retired" && value.next_due_on !== null)
    || (value.status !== "retired" && value.next_due_on === null)
    || (value.status !== "retired" && value.schedule_type === "one_time"
      && value.next_due_on !== value.anchor_on)
    || (value.status === "retired" && (
      value.can_edit || value.can_activate || value.can_retire
    ))
    || (value.can_edit && value.status === "retired")
    || (value.can_activate && value.status !== "draft")
    || (value.can_retire && value.status === "retired")) {
    throw new ApplicationQueryError("service obligations");
  }
  return {
    serviceObligationId: value.service_obligation_id as string,
    code: value.code as string,
    title: value.title as string,
    description: value.description as string | null,
    status: value.status as ServiceObligationStatus,
    scheduleType: value.schedule_type as ServiceObligationScheduleType,
    anchorOn: value.anchor_on as string,
    nextDueOn: value.next_due_on as string | null,
    createdAt: value.created_at as string,
    updatedAt: value.updated_at as string,
    canEdit: value.can_edit,
    canActivate: value.can_activate,
    canRetire: value.can_retire,
  };
}

const STATUS_ORDER: Record<ServiceObligationStatus, number> = {
  active: 1, draft: 2, retired: 3,
};

function compareRows(
  left: ServiceObligationRow,
  right: ServiceObligationRow,
): number {
  const status = STATUS_ORDER[left.status] - STATUS_ORDER[right.status];
  if (status !== 0) return status;
  const leftTitle = left.title.toLowerCase();
  const rightTitle = right.title.toLowerCase();
  if (leftTitle < rightTitle) return -1;
  if (leftTitle > rightTitle) return 1;
  if (left.code < right.code) return -1;
  if (left.code > right.code) return 1;
  const created = Date.parse(left.createdAt) - Date.parse(right.createdAt);
  if (created !== 0) return created;
  return left.serviceObligationId < right.serviceObligationId ? -1
    : left.serviceObligationId > right.serviceObligationId ? 1 : 0;
}

export async function loadServiceObligations(
  clientServiceId: string,
  scope: ServiceObligationScope = "current",
  limit = 100,
): Promise<ServiceObligationRow[]> {
  if (!isCanonicalUuid(clientServiceId)
    || !SCOPES.has(scope)
    || !Number.isSafeInteger(limit)
    || limit < 1
    || limit > 200) {
    throw new ApplicationQueryError("service obligations");
  }
  const { supabase, organizationId } = await getCurrentContext();
  const rawRows = requireQueryArrayData(
    "service obligations",
    await (supabase as unknown as RpcClient).rpc("get_service_obligations", {
      p_org_id: organizationId,
      p_client_service_id: clientServiceId,
      p_scope: scope,
      p_limit: limit,
    }),
    limit,
  );
  const rows = rawRows.map(rowFromDatabase);
  for (let index = 1; index < rows.length; index += 1) {
    if (compareRows(rows[index - 1], rows[index]) > 0) {
      throw new ApplicationQueryError("service obligations");
    }
  }
  return rows;
}

export async function loadServiceObligation(
  clientServiceId: string,
  serviceObligationId: string,
): Promise<ServiceObligationRow | null> {
  if (!isCanonicalUuid(clientServiceId)
    || !isCanonicalUuid(serviceObligationId)) {
    throw new ApplicationQueryError("service obligation detail");
  }
  const { supabase, organizationId } = await getCurrentContext();
  const rawRows = requireQueryArrayData(
    "service obligation detail",
    await (supabase as unknown as RpcClient).rpc("get_service_obligation", {
      p_org_id: organizationId,
      p_client_service_id: clientServiceId,
      p_service_obligation_id: serviceObligationId,
    }),
    1,
  );
  return rawRows.length === 0 ? null : rowFromDatabase(rawRows[0]);
}

export function serviceObligationCommandFailure(
  error: unknown,
): ServiceObligationCommandFailure {
  const message = typeof error === "object" && error !== null
    && "message" in error ? String(error.message) : "";
  for (const token of [
    "SERVICE_OBLIGATION_OPERATION_CONFLICT",
    "SERVICE_OBLIGATION_SCHEDULE_IMMUTABLE",
    "SERVICE_OBLIGATION_PARENT_INVALID_STATE",
    "SERVICE_OBLIGATION_CODE_CONFLICT",
    "SERVICE_OBLIGATION_INVALID_STATE",
    "SERVICE_OBLIGATION_INVALID_INPUT",
    "SERVICE_OBLIGATION_NOT_FOUND",
    "SERVICE_OBLIGATION_NO_CHANGE",
    "ORGANIZATION_TIMEZONE_INVALID",
    "NOT_AUTHORIZED",
  ] as const) {
    if (message.includes(token)) return token;
  }
  return "SERVICE_OBLIGATION_COMMAND_FAILED";
}

function commandResult(value: unknown): ServiceObligationCommandResult {
  if (!exactEnumerableDataObject(value, COMMAND_KEYS)
    || !validateCore(value)
    || typeof value.replayed !== "boolean") {
    throw new ApplicationQueryError("service obligation command");
  }
  return {
    serviceObligationId: value.service_obligation_id as string,
    code: value.code as string,
    title: value.title as string,
    description: value.description as string | null,
    status: value.status as ServiceObligationStatus,
    scheduleType: value.schedule_type as ServiceObligationScheduleType,
    anchorOn: value.anchor_on as string,
    createdAt: value.created_at as string,
    updatedAt: value.updated_at as string,
    replayed: value.replayed,
  };
}

export async function executeServiceObligationCommand(
  rpcName: ServiceObligationCommandName,
  args: Record<string, unknown>,
): Promise<ServiceObligationCommandResult> {
  const { supabase, organizationId } = await getCurrentContext();
  const result = await (supabase as unknown as RpcClient).rpc(rpcName, {
    p_org_id: organizationId,
    ...args,
  });
  if (result.error) throw result.error;
  if (!Array.isArray(result.data) || result.data.length !== 1) {
    throw new ApplicationQueryError("service obligation command");
  }
  return commandResult(result.data[0]);
}

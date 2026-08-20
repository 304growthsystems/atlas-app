import "server-only";

import { z } from "zod";

import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError, requireQueryArrayData } from "@/lib/query";
import {
  hasExactOwnDataKeys,
  isCanonicalIsoTimestamp,
  isCanonicalUuid,
} from "@/lib/validation";

export type ClientServiceStatus = "draft" | "active" | "paused" | "ended";
export type ClientServiceScope = "current" | "ended" | "all";
export type ClientServiceCommandName =
  | "create_client_service"
  | "set_client_service_owner"
  | "activate_client_service"
  | "pause_client_service"
  | "resume_client_service"
  | "end_client_service";
export type ClientServiceCommandFailure =
  | "NOT_AUTHORIZED"
  | "CLIENT_SERVICE_NOT_FOUND"
  | "CLIENT_SERVICE_INVALID_INPUT"
  | "CLIENT_SERVICE_ALREADY_CURRENT"
  | "CLIENT_SERVICE_INVALID_STATE"
  | "CLIENT_SERVICE_OWNER_INVALID"
  | "CLIENT_SERVICE_OWNER_REQUIRED"
  | "CLIENT_SERVICE_DEFINITION_INACTIVE"
  | "CLIENT_SERVICE_CLIENT_INACTIVE"
  | "CLIENT_SERVICE_NO_CHANGE"
  | "CLIENT_SERVICE_OPERATION_CONFLICT"
  | "ORGANIZATION_TIMEZONE_INVALID"
  | "CLIENT_SERVICE_COMMAND_FAILED";

export type ClientServiceRow = {
  clientServiceId: string;
  serviceDefinitionId: string;
  serviceCode: string;
  serviceName: string;
  status: ClientServiceStatus;
  startedOn: string | null;
  endedOn: string | null;
  primaryOwnerDisplayName: string | null;
  hasPrimaryOwner: boolean;
  primaryOwnerInactive: boolean;
  createdAt: string;
  updatedAt: string;
  canAssignOwner: boolean;
  canActivate: boolean;
  canPause: boolean;
  canResume: boolean;
  canEnd: boolean;
};

export type ClientServiceOwnerOption = {
  membershipId: string;
  displayName: string;
  role: "owner" | "administrator";
};

export type ClientServiceCommandResult = {
  clientServiceId: string;
  serviceDefinitionId: string;
  status: ClientServiceStatus;
  startedOn: string | null;
  endedOn: string | null;
  hasPrimaryOwner: boolean;
  createdAt: string;
  updatedAt: string;
  replayed: boolean;
};

export type CatalogClientServiceAssignmentResult = {
  serviceCode: string;
  status: "draft";
  replayed: boolean;
};

type RpcClient = {
  rpc: (name: string, args: Record<string, unknown>) => PromiseLike<{
    data: unknown;
    error: unknown;
  }>;
};

const ROW_KEYS = [
  "client_service_id", "service_definition_id", "service_code",
  "service_name", "status", "started_on", "ended_on",
  "primary_owner_display_name", "has_primary_owner",
  "primary_owner_inactive", "created_at", "updated_at",
  "can_assign_owner", "can_activate", "can_pause", "can_resume", "can_end",
] as const;
const OWNER_OPTION_KEYS = ["membership_id", "display_name", "role"] as const;
const COMMAND_KEYS = [
  "client_service_id", "service_definition_id", "status", "started_on",
  "ended_on", "has_primary_owner", "created_at", "updated_at", "replayed",
] as const;
const CATALOG_ASSIGNMENT_KEYS = ["service_code", "status", "replayed"] as const;
const STATUSES = new Set<ClientServiceStatus>([
  "draft", "active", "paused", "ended",
]);
const SCOPES = new Set<ClientServiceScope>(["current", "ended", "all"]);
const OWNER_ROLES = new Set(["owner", "administrator"]);
const DATE = z.iso.date();
const SERVICE_CODE = /^[a-z][a-z0-9_]{0,63}$/;
const UNSAFE_TEXT = /[<>\u0000-\u001f\u007f-\u009f]/u;

function exactEnumerableObject(
  value: unknown,
  keys: readonly string[],
): value is Record<string, unknown> {
  if (!hasExactOwnDataKeys(value, keys)) return false;
  const descriptors = Object.getOwnPropertyDescriptors(value);
  return keys.every((key) => descriptors[key]?.enumerable === true);
}

function validStatus(value: unknown): value is ClientServiceStatus {
  return typeof value === "string"
    && STATUSES.has(value as ClientServiceStatus);
}

function validDate(value: unknown): value is string {
  return typeof value === "string" && DATE.safeParse(value).success;
}

function validDisplayText(value: unknown, maximum: number): value is string {
  return typeof value === "string"
    && value === value.normalize("NFKC").trim()
    && [...value].length >= 1
    && [...value].length <= maximum
    && !UNSAFE_TEXT.test(value);
}

function validLifecycleShape(row: Record<string, unknown>): boolean {
  const started = row.started_on;
  const ended = row.ended_on;
  const hasOwner = row.has_primary_owner;
  if (!(started === null || validDate(started))
    || !(ended === null || validDate(ended))) return false;
  if (row.status === "draft") return started === null && ended === null;
  if (row.status === "active" || row.status === "paused") {
    return started !== null && ended === null && hasOwner === true;
  }
  return ended !== null && (started === null || ended >= started);
}

function validCapabilities(row: Record<string, unknown>): boolean {
  const booleans = [
    row.can_assign_owner, row.can_activate, row.can_pause,
    row.can_resume, row.can_end,
  ];
  if (!booleans.every((value) => typeof value === "boolean")) return false;
  if (row.can_assign_owner && row.status === "ended") return false;
  if (row.can_activate && (
    row.status !== "draft"
    || row.has_primary_owner !== true
    || row.primary_owner_inactive === true
  )) return false;
  if (row.can_pause && row.status !== "active") return false;
  if (row.can_resume && (
    row.status !== "paused"
    || row.has_primary_owner !== true
    || row.primary_owner_inactive === true
  )) return false;
  if (row.can_end && row.status === "ended") return false;
  return true;
}

function databaseRow(value: unknown): ClientServiceRow {
  if (!exactEnumerableObject(value, ROW_KEYS)
    || !isCanonicalUuid(value.client_service_id)
    || !isCanonicalUuid(value.service_definition_id)
    || typeof value.service_code !== "string"
    || !SERVICE_CODE.test(value.service_code)
    || !validDisplayText(value.service_name, 120)
    || !validStatus(value.status)
    || !(value.primary_owner_display_name === null
      || validDisplayText(value.primary_owner_display_name, 160))
    || typeof value.has_primary_owner !== "boolean"
    || typeof value.primary_owner_inactive !== "boolean"
    || (!value.has_primary_owner && (
      value.primary_owner_display_name !== null
      || value.primary_owner_inactive
    ))
    || !isCanonicalIsoTimestamp(value.created_at)
    || !isCanonicalIsoTimestamp(value.updated_at)
    || !validLifecycleShape(value)
    || !validCapabilities(value)) {
    throw new ApplicationQueryError("client services");
  }

  return {
    clientServiceId: value.client_service_id,
    serviceDefinitionId: value.service_definition_id,
    serviceCode: value.service_code,
    serviceName: value.service_name,
    status: value.status,
    startedOn: value.started_on as string | null,
    endedOn: value.ended_on as string | null,
    primaryOwnerDisplayName: value.primary_owner_display_name,
    hasPrimaryOwner: value.has_primary_owner,
    primaryOwnerInactive: value.primary_owner_inactive,
    createdAt: value.created_at,
    updatedAt: value.updated_at,
    canAssignOwner: value.can_assign_owner as boolean,
    canActivate: value.can_activate as boolean,
    canPause: value.can_pause as boolean,
    canResume: value.can_resume as boolean,
    canEnd: value.can_end as boolean,
  };
}

const STATUS_ORDER: Record<ClientServiceStatus, number> = {
  active: 1, paused: 2, draft: 3, ended: 4,
};

function compareRows(left: ClientServiceRow, right: ClientServiceRow): number {
  const status = STATUS_ORDER[left.status] - STATUS_ORDER[right.status];
  if (status !== 0) return status;
  if (left.status === "ended" && right.status === "ended") {
    const ended = (right.endedOn ?? "").localeCompare(left.endedOn ?? "");
    if (ended !== 0) return ended;
  }
  const leftName = left.serviceName.toLowerCase();
  const rightName = right.serviceName.toLowerCase();
  const name = leftName < rightName ? -1 : leftName > rightName ? 1 : 0;
  if (name !== 0) return name;
  const created = Date.parse(left.createdAt) - Date.parse(right.createdAt);
  if (created !== 0) return created;
  return left.clientServiceId < right.clientServiceId ? -1
    : left.clientServiceId > right.clientServiceId ? 1 : 0;
}

export async function loadClientServices(
  clientId: string,
  scope: ClientServiceScope = "current",
  limit = 100,
): Promise<ClientServiceRow[]> {
  if (!isCanonicalUuid(clientId)
    || !SCOPES.has(scope)
    || !Number.isSafeInteger(limit)
    || limit < 1
    || limit > 200) {
    throw new ApplicationQueryError("client services");
  }

  const { supabase, organizationId } = await getCurrentContext();
  const rawRows = requireQueryArrayData(
    "client services",
    await (supabase as unknown as RpcClient).rpc("get_client_services", {
      p_org_id: organizationId,
      p_client_id: clientId,
      p_scope: scope,
      p_limit: limit,
    }),
    limit,
  );
  const rows = rawRows.map(databaseRow);
  for (let index = 1; index < rows.length; index += 1) {
    if (compareRows(rows[index - 1], rows[index]) > 0) {
      throw new ApplicationQueryError("client services");
    }
  }
  return rows;
}

export async function loadClientService(
  clientId: string,
  clientServiceId: string,
): Promise<ClientServiceRow | null> {
  if (!isCanonicalUuid(clientId) || !isCanonicalUuid(clientServiceId)) {
    throw new ApplicationQueryError("client service detail");
  }
  const { supabase, organizationId } = await getCurrentContext();
  const rawRows = requireQueryArrayData(
    "client service detail",
    await (supabase as unknown as RpcClient).rpc("get_client_service", {
      p_org_id: organizationId,
      p_client_id: clientId,
      p_client_service_id: clientServiceId,
    }),
    1,
  );
  return rawRows.length === 0 ? null : databaseRow(rawRows[0]);
}

export async function loadClientServiceOwnerOptions(): Promise<
  ClientServiceOwnerOption[]
> {
  const { supabase, organizationId } = await getCurrentContext();
  const rawRows = requireQueryArrayData(
    "client service owner options",
    await (supabase as unknown as RpcClient).rpc(
      "get_client_service_owner_options",
      { p_org_id: organizationId },
    ),
    1000,
  );
  const rows = rawRows.map((value): ClientServiceOwnerOption => {
    if (!exactEnumerableObject(value, OWNER_OPTION_KEYS)
      || !isCanonicalUuid(value.membership_id)
      || !validDisplayText(value.display_name, 160)
      || typeof value.role !== "string"
      || !OWNER_ROLES.has(value.role)) {
      throw new ApplicationQueryError("client service owner options");
    }
    return {
      membershipId: value.membership_id,
      displayName: value.display_name,
      role: value.role as ClientServiceOwnerOption["role"],
    };
  });
  for (let index = 1; index < rows.length; index += 1) {
    const left = rows[index - 1];
    const right = rows[index];
    const leftName = left.displayName.toLowerCase();
    const rightName = right.displayName.toLowerCase();
    const order = leftName < rightName ? -1 : leftName > rightName ? 1
      : left.role < right.role ? -1 : left.role > right.role ? 1
        : left.membershipId < right.membershipId ? -1
          : left.membershipId > right.membershipId ? 1 : 0;
    if (order > 0) {
      throw new ApplicationQueryError("client service owner options");
    }
  }
  return rows;
}

export function clientServiceCommandFailure(
  error: unknown,
): ClientServiceCommandFailure {
  const message = typeof error === "object" && error !== null
    && "message" in error ? String(error.message) : "";
  for (const token of [
    "CLIENT_SERVICE_OPERATION_CONFLICT",
    "CLIENT_SERVICE_ALREADY_CURRENT",
    "CLIENT_SERVICE_DEFINITION_INACTIVE",
    "CLIENT_SERVICE_CLIENT_INACTIVE",
    "CLIENT_SERVICE_OWNER_REQUIRED",
    "CLIENT_SERVICE_OWNER_INVALID",
    "CLIENT_SERVICE_INVALID_STATE",
    "CLIENT_SERVICE_INVALID_INPUT",
    "CLIENT_SERVICE_NOT_FOUND",
    "CLIENT_SERVICE_NO_CHANGE",
    "ORGANIZATION_TIMEZONE_INVALID",
    "NOT_AUTHORIZED",
  ] as const) {
    if (message.includes(token)) return token;
  }
  return "CLIENT_SERVICE_COMMAND_FAILED";
}

function commandResult(value: unknown): ClientServiceCommandResult {
  if (!exactEnumerableObject(value, COMMAND_KEYS)
    || !isCanonicalUuid(value.client_service_id)
    || !isCanonicalUuid(value.service_definition_id)
    || !validStatus(value.status)
    || typeof value.has_primary_owner !== "boolean"
    || !isCanonicalIsoTimestamp(value.created_at)
    || !isCanonicalIsoTimestamp(value.updated_at)
    || typeof value.replayed !== "boolean"
    || !validLifecycleShape(value)) {
    throw new ApplicationQueryError("client service command");
  }
  return {
    clientServiceId: value.client_service_id,
    serviceDefinitionId: value.service_definition_id,
    status: value.status,
    startedOn: value.started_on as string | null,
    endedOn: value.ended_on as string | null,
    hasPrimaryOwner: value.has_primary_owner,
    createdAt: value.created_at,
    updatedAt: value.updated_at,
    replayed: value.replayed,
  };
}

export async function executeClientServiceCommand(
  rpcName: ClientServiceCommandName,
  args: Record<string, unknown>,
): Promise<ClientServiceCommandResult> {
  const { supabase, organizationId } = await getCurrentContext();
  const result = await (supabase as unknown as RpcClient).rpc(rpcName, {
    p_org_id: organizationId,
    ...args,
  });
  if (result.error) throw result.error;
  if (!Array.isArray(result.data) || result.data.length !== 1) {
    throw new ApplicationQueryError("client service command");
  }
  return commandResult(result.data[0]);
}

export async function executeCatalogClientServiceAssignment(
  args: Record<string, unknown>,
): Promise<CatalogClientServiceAssignmentResult> {
  const { supabase, organizationId } = await getCurrentContext();
  const result = await (supabase as unknown as RpcClient).rpc(
    "create_client_service_from_catalog",
    { p_org_id: organizationId, ...args },
  );
  if (result.error) throw result.error;
  if (!Array.isArray(result.data) || result.data.length !== 1) {
    throw new ApplicationQueryError("catalog Client Service assignment");
  }
  const value = result.data[0];
  if (!exactEnumerableObject(value, CATALOG_ASSIGNMENT_KEYS)
    || typeof value.service_code !== "string"
    || !SERVICE_CODE.test(value.service_code)
    || value.status !== "draft"
    || typeof value.replayed !== "boolean") {
    throw new ApplicationQueryError("catalog Client Service assignment");
  }
  return {
    serviceCode: value.service_code,
    status: value.status,
    replayed: value.replayed,
  };
}

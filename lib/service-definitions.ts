import "server-only";

import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError, requireQueryArrayData } from "@/lib/query";
import {
  hasExactOwnDataKeys,
  isCanonicalIsoTimestamp,
  isCanonicalUuid,
} from "@/lib/validation";

export type ServiceDefinitionStatus = "draft" | "active" | "retired";
export type ServiceDefinitionStatusScope = ServiceDefinitionStatus | "all";
export type ServiceDefinitionCommandName =
  | "create_service_definition"
  | "update_service_definition"
  | "activate_service_definition"
  | "retire_service_definition";
export type ServiceDefinitionCommandFailure =
  | "NOT_AUTHORIZED"
  | "SERVICE_DEFINITION_NOT_FOUND"
  | "SERVICE_DEFINITION_INVALID_INPUT"
  | "SERVICE_DEFINITION_CODE_CONFLICT"
  | "SERVICE_DEFINITION_OPERATION_CONFLICT"
  | "SERVICE_DEFINITION_INVALID_STATE"
  | "SERVICE_DEFINITION_STALE"
  | "SERVICE_DEFINITION_NO_CHANGE"
  | "SERVICE_DEFINITION_COMMAND_FAILED";

export type ServiceDefinitionRow = {
  serviceDefinitionId: string;
  code: string;
  name: string;
  description: string | null;
  status: ServiceDefinitionStatus;
  createdAt: string;
  updatedAt: string;
  canEdit: boolean;
  canActivate: boolean;
  canRetire: boolean;
};

export type ServiceCatalogRow = {
  serviceCode: string;
  name: string;
  description: string | null;
  status: ServiceDefinitionStatus;
  createdAt: string;
  updatedAt: string;
  canEdit: boolean;
  canActivate: boolean;
  canRetire: boolean;
};

export type ServiceCatalogCommandName =
  | "create_service_catalog_entry"
  | "update_service_catalog_entry"
  | "activate_service_catalog_entry"
  | "retire_service_catalog_entry";

export type ServiceCatalogCommandResult = Omit<
  ServiceCatalogRow,
  "canEdit" | "canActivate" | "canRetire"
> & { replayed: boolean };

export type ServiceDefinitionCommandResult = Omit<
  ServiceDefinitionRow,
  "canEdit" | "canActivate" | "canRetire"
> & { replayed: boolean };

type RpcClient = {
  rpc: (name: string, args: Record<string, unknown>) => PromiseLike<{
    data: unknown;
    error: unknown;
  }>;
};

const ROW_KEYS = [
  "service_definition_id", "code", "name", "description", "status",
  "created_at", "updated_at", "can_edit", "can_activate", "can_retire",
] as const;
const COMMAND_KEYS = [
  "service_definition_id", "code", "name", "description", "status",
  "created_at", "updated_at", "replayed",
] as const;
const CATALOG_ROW_KEYS = [
  "service_code", "name", "description", "status", "created_at",
  "updated_at", "can_edit", "can_activate", "can_retire",
] as const;
const CATALOG_COMMAND_KEYS = [
  "service_code", "name", "description", "status", "created_at",
  "updated_at", "replayed",
] as const;
const STATUSES = new Set<ServiceDefinitionStatus>([
  "draft", "active", "retired",
]);
const STATUS_SCOPES = new Set<ServiceDefinitionStatusScope>([
  "draft", "active", "retired", "all",
]);
const CODE_PATTERN = /^[a-z][a-z0-9_]{0,63}$/;
const UNSAFE_TEXT_PATTERN = /[<>\u0000-\u001f\u007f-\u009f]/u;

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

function validStatus(value: unknown): value is ServiceDefinitionStatus {
  return typeof value === "string"
    && STATUSES.has(value as ServiceDefinitionStatus);
}

function rowFromDatabase(value: unknown): ServiceDefinitionRow {
  if (!exactEnumerableDataObject(value, ROW_KEYS)
    || !isCanonicalUuid(value.service_definition_id)
    || typeof value.code !== "string" || !CODE_PATTERN.test(value.code)
    || !safeCanonicalText(value.name, 120)
    || !(value.description === null
      || safeCanonicalText(value.description, 1000))
    || !validStatus(value.status)
    || !isCanonicalIsoTimestamp(value.created_at)
    || !isCanonicalIsoTimestamp(value.updated_at)
    || typeof value.can_edit !== "boolean"
    || typeof value.can_activate !== "boolean"
    || typeof value.can_retire !== "boolean") {
    throw new ApplicationQueryError("service definitions");
  }

  return {
    serviceDefinitionId: value.service_definition_id,
    code: value.code,
    name: value.name,
    description: value.description,
    status: value.status,
    createdAt: value.created_at,
    updatedAt: value.updated_at,
    canEdit: value.can_edit,
    canActivate: value.can_activate,
    canRetire: value.can_retire,
  };
}

function catalogRowFromDatabase(value: unknown): ServiceCatalogRow {
  if (!exactEnumerableDataObject(value, CATALOG_ROW_KEYS)
    || typeof value.service_code !== "string" || !CODE_PATTERN.test(value.service_code)
    || !safeCanonicalText(value.name, 120)
    || !(value.description === null || safeCanonicalText(value.description, 1000))
    || !validStatus(value.status)
    || !isCanonicalIsoTimestamp(value.created_at)
    || !isCanonicalIsoTimestamp(value.updated_at)
    || typeof value.can_edit !== "boolean"
    || typeof value.can_activate !== "boolean"
    || typeof value.can_retire !== "boolean") {
    throw new ApplicationQueryError("service catalog");
  }
  return {
    serviceCode: value.service_code,
    name: value.name,
    description: value.description,
    status: value.status,
    createdAt: value.created_at,
    updatedAt: value.updated_at,
    canEdit: value.can_edit,
    canActivate: value.can_activate,
    canRetire: value.can_retire,
  };
}

function compareCatalogRows(
  left: ServiceDefinitionRow,
  right: ServiceDefinitionRow,
): number {
  const leftName = left.name.toLowerCase();
  const rightName = right.name.toLowerCase();
  if (leftName < rightName) return -1;
  if (leftName > rightName) return 1;
  if (left.code < right.code) return -1;
  if (left.code > right.code) return 1;
  return left.serviceDefinitionId < right.serviceDefinitionId ? -1
    : left.serviceDefinitionId > right.serviceDefinitionId ? 1 : 0;
}

export async function loadServiceDefinitions(
  status: ServiceDefinitionStatusScope = "active",
  limit = 100,
): Promise<ServiceDefinitionRow[]> {
  if (!STATUS_SCOPES.has(status)
    || !Number.isSafeInteger(limit)
    || limit < 1
    || limit > 200) {
    throw new ApplicationQueryError("service definitions");
  }

  const { supabase, organizationId } = await getCurrentContext();
  const rawRows = requireQueryArrayData(
    "service definitions",
    await (supabase as unknown as RpcClient).rpc("get_service_definitions", {
      p_org_id: organizationId,
      p_status: status,
      p_limit: limit,
    }),
    limit,
  );
  const rows = rawRows.map(rowFromDatabase);
  for (let index = 1; index < rows.length; index += 1) {
    if (compareCatalogRows(rows[index - 1], rows[index]) > 0) {
      throw new ApplicationQueryError("service definitions");
    }
  }
  return rows;
}

export async function loadServiceCatalog(
  status: ServiceDefinitionStatusScope = "active",
  limit = 100,
): Promise<ServiceCatalogRow[]> {
  if (!STATUS_SCOPES.has(status)
    || !Number.isSafeInteger(limit)
    || limit < 1
    || limit > 200) {
    throw new ApplicationQueryError("service catalog");
  }
  const { supabase, organizationId } = await getCurrentContext();
  const rawRows = requireQueryArrayData(
    "service catalog",
    await (supabase as unknown as RpcClient).rpc("get_service_catalog", {
      p_org_id: organizationId,
      p_status: status,
      p_limit: limit,
    }),
    limit,
  );
  const rows = rawRows.map(catalogRowFromDatabase);
  for (let index = 1; index < rows.length; index += 1) {
    const left = rows[index - 1];
    const right = rows[index];
    const leftName = left.name.toLowerCase();
    const rightName = right.name.toLowerCase();
    if (leftName > rightName
      || (leftName === rightName && left.serviceCode > right.serviceCode)) {
      throw new ApplicationQueryError("service catalog");
    }
  }
  return rows;
}

export function serviceDefinitionCommandFailure(
  error: unknown,
): ServiceDefinitionCommandFailure {
  const message = typeof error === "object" && error !== null
    && "message" in error ? String(error.message) : "";
  for (const token of [
    "SERVICE_DEFINITION_OPERATION_CONFLICT",
    "SERVICE_DEFINITION_CODE_CONFLICT",
    "SERVICE_DEFINITION_INVALID_STATE",
    "SERVICE_DEFINITION_STALE",
    "SERVICE_DEFINITION_INVALID_INPUT",
    "SERVICE_DEFINITION_NOT_FOUND",
    "SERVICE_DEFINITION_NO_CHANGE",
    "NOT_AUTHORIZED",
  ] as const) {
    if (message.includes(token)) return token;
  }
  return "SERVICE_DEFINITION_COMMAND_FAILED";
}

function catalogCommandResult(value: unknown): ServiceCatalogCommandResult {
  if (!exactEnumerableDataObject(value, CATALOG_COMMAND_KEYS)
    || typeof value.service_code !== "string" || !CODE_PATTERN.test(value.service_code)
    || !safeCanonicalText(value.name, 120)
    || !(value.description === null || safeCanonicalText(value.description, 1000))
    || !validStatus(value.status)
    || !isCanonicalIsoTimestamp(value.created_at)
    || !isCanonicalIsoTimestamp(value.updated_at)
    || typeof value.replayed !== "boolean") {
    throw new ApplicationQueryError("service catalog command");
  }
  return {
    serviceCode: value.service_code,
    name: value.name,
    description: value.description,
    status: value.status,
    createdAt: value.created_at,
    updatedAt: value.updated_at,
    replayed: value.replayed,
  };
}

export async function executeServiceCatalogCommand(
  rpcName: ServiceCatalogCommandName,
  args: Record<string, unknown>,
): Promise<ServiceCatalogCommandResult> {
  const { supabase, organizationId } = await getCurrentContext();
  const result = await (supabase as unknown as RpcClient).rpc(rpcName, {
    p_org_id: organizationId,
    ...args,
  });
  if (result.error) throw result.error;
  if (!Array.isArray(result.data) || result.data.length !== 1) {
    throw new ApplicationQueryError("service catalog command");
  }
  return catalogCommandResult(result.data[0]);
}

function commandResult(value: unknown): ServiceDefinitionCommandResult {
  if (!exactEnumerableDataObject(value, COMMAND_KEYS)
    || !isCanonicalUuid(value.service_definition_id)
    || typeof value.code !== "string" || !CODE_PATTERN.test(value.code)
    || !safeCanonicalText(value.name, 120)
    || !(value.description === null
      || safeCanonicalText(value.description, 1000))
    || !validStatus(value.status)
    || !isCanonicalIsoTimestamp(value.created_at)
    || !isCanonicalIsoTimestamp(value.updated_at)
    || typeof value.replayed !== "boolean") {
    throw new ApplicationQueryError("service definition command");
  }
  return {
    serviceDefinitionId: value.service_definition_id,
    code: value.code,
    name: value.name,
    description: value.description,
    status: value.status,
    createdAt: value.created_at,
    updatedAt: value.updated_at,
    replayed: value.replayed,
  };
}

export async function executeServiceDefinitionCommand(
  rpcName: ServiceDefinitionCommandName,
  args: Record<string, unknown>,
): Promise<ServiceDefinitionCommandResult> {
  const { supabase, organizationId } = await getCurrentContext();
  const result = await (supabase as unknown as RpcClient).rpc(rpcName, {
    p_org_id: organizationId,
    ...args,
  });
  if (result.error) throw result.error;
  if (!Array.isArray(result.data) || result.data.length !== 1) {
    throw new ApplicationQueryError("service definition command");
  }
  return commandResult(result.data[0]);
}

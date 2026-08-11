import "server-only";

import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError, requireQueryArrayData } from "@/lib/query";
import { isCanonicalUuid } from "@/lib/validation";

export type ClientStatusScope = "active" | "archived" | "all";
export type ClientCommandFailure =
  | "NOT_AUTHORIZED"
  | "CLIENT_NOT_FOUND"
  | "CLIENT_INVALID_INPUT"
  | "CLIENT_NAME_CONFLICT"
  | "CLIENT_ACCOUNT_OWNER_INVALID"
  | "CLIENT_OPERATION_CONFLICT"
  | "CLIENT_ACTIVE_SERVICE_BLOCK"
  | "CLIENT_NO_CHANGE"
  | "CLIENT_COMMAND_FAILED";

export type ClientRow = {
  clientId: string;
  name: string;
  status: "active" | "archived";
  primaryAccountOwnerDisplayName: string | null;
  hasAccountOwner: boolean;
  isAdvertiser: boolean;
  advertiserStatus: "active" | "archived" | null;
  createdAt: string;
  updatedAt: string;
  canEdit: boolean;
  canAssignOwner: boolean;
  canArchive: boolean;
};

export type ClientAccountOwnerOption = {
  membershipId: string;
  displayName: string;
  role: "owner" | "administrator" | "sales_manager" | "salesperson";
};

export type ClientCommandResult = {
  clientId: string;
  name: string;
  status: "active" | "archived";
  primaryAccountOwnerMembershipId: string | null;
  updatedAt: string;
  replayed: boolean;
};

type RpcClient = {
  rpc: (name: string, args: Record<string, unknown>) => PromiseLike<{
    data: unknown;
    error: unknown;
  }>;
};

const CLIENT_ROW_KEYS = [
  "client_id", "name", "status", "primary_account_owner_display_name",
  "has_account_owner", "is_advertiser", "advertiser_status", "created_at",
  "updated_at", "can_edit", "can_assign_owner", "can_archive",
] as const;
const OWNER_OPTION_KEYS = ["membership_id", "display_name", "role"] as const;
const COMMAND_ROW_KEYS = [
  "client_id", "name", "status", "primary_account_owner_membership_id",
  "updated_at", "replayed",
] as const;
const STATUS = new Set(["active", "archived"]);
const OWNER_ROLES = new Set([
  "owner", "administrator", "sales_manager", "salesperson",
]);

function exactObject(value: unknown, keys: readonly string[]): value is Record<string, unknown> {
  if (value === null || typeof value !== "object" || Array.isArray(value)) return false;
  return Object.keys(value).length === keys.length
    && keys.every((key) => Object.hasOwn(value, key));
}

function validTimestamp(value: unknown): value is string {
  return typeof value === "string" && Number.isFinite(Date.parse(value));
}

function clientRow(value: unknown): ClientRow {
  if (!exactObject(value, CLIENT_ROW_KEYS)
    || !isCanonicalUuid(String(value.client_id))
    || typeof value.name !== "string" || value.name.length < 1 || value.name.length > 160
    || !STATUS.has(String(value.status))
    || !(value.primary_account_owner_display_name === null
      || typeof value.primary_account_owner_display_name === "string")
    || typeof value.has_account_owner !== "boolean"
    || typeof value.is_advertiser !== "boolean"
    || !(value.advertiser_status === null || STATUS.has(String(value.advertiser_status)))
    || !validTimestamp(value.created_at) || !validTimestamp(value.updated_at)
    || typeof value.can_edit !== "boolean"
    || typeof value.can_assign_owner !== "boolean"
    || typeof value.can_archive !== "boolean"
  ) {
    throw new ApplicationQueryError("client directory");
  }
  return {
    clientId: value.client_id as string,
    name: value.name,
    status: value.status as ClientRow["status"],
    primaryAccountOwnerDisplayName: value.primary_account_owner_display_name,
    hasAccountOwner: value.has_account_owner,
    isAdvertiser: value.is_advertiser,
    advertiserStatus: value.advertiser_status as ClientRow["advertiserStatus"],
    createdAt: value.created_at,
    updatedAt: value.updated_at,
    canEdit: value.can_edit,
    canAssignOwner: value.can_assign_owner,
    canArchive: value.can_archive,
  };
}

export async function loadClients(
  status: ClientStatusScope = "active",
  limit = 100,
): Promise<ClientRow[]> {
  if (!["active", "archived", "all"].includes(status)
    || !Number.isSafeInteger(limit) || limit < 1 || limit > 200) {
    throw new ApplicationQueryError("client directory");
  }
  const { supabase, organizationId } = await getCurrentContext();
  const rows = requireQueryArrayData(
    "client directory",
    await (supabase as unknown as RpcClient).rpc("get_clients", {
      p_org_id: organizationId,
      p_status: status,
      p_limit: limit,
    }),
    limit,
  );
  return rows.map(clientRow);
}

export async function loadClient(clientId: string): Promise<ClientRow | null> {
  if (!isCanonicalUuid(clientId)) {
    throw new ApplicationQueryError("client detail");
  }
  const { supabase, organizationId } = await getCurrentContext();
  const rows = requireQueryArrayData(
    "client detail",
    await (supabase as unknown as RpcClient).rpc("get_client", {
      p_org_id: organizationId,
      p_client_id: clientId,
    }),
    1,
  );
  return rows.length === 0 ? null : clientRow(rows[0]);
}

export async function loadClientAccountOwnerOptions(): Promise<ClientAccountOwnerOption[]> {
  const { supabase, organizationId } = await getCurrentContext();
  const rows = requireQueryArrayData(
    "client account owner options",
    await (supabase as unknown as RpcClient).rpc(
      "get_client_account_owner_options",
      { p_org_id: organizationId },
    ),
    1000,
  );
  return rows.map((value) => {
    if (!exactObject(value, OWNER_OPTION_KEYS)
      || !isCanonicalUuid(String(value.membership_id))
      || typeof value.display_name !== "string" || !value.display_name.trim()
      || !OWNER_ROLES.has(String(value.role))) {
      throw new ApplicationQueryError("client account owner options");
    }
    return {
      membershipId: value.membership_id as string,
      displayName: value.display_name,
      role: value.role as ClientAccountOwnerOption["role"],
    };
  });
}

export function clientCommandFailure(error: unknown): ClientCommandFailure {
  const message = typeof error === "object" && error !== null && "message" in error
    ? String(error.message) : "";
  for (const token of [
    "CLIENT_ACTIVE_SERVICE_BLOCK", "CLIENT_ACCOUNT_OWNER_INVALID",
    "CLIENT_OPERATION_CONFLICT", "CLIENT_NAME_CONFLICT", "CLIENT_NOT_FOUND",
    "CLIENT_INVALID_INPUT", "CLIENT_NO_CHANGE", "NOT_AUTHORIZED",
  ] as const) {
    if (message.includes(token)) return token;
  }
  return "CLIENT_COMMAND_FAILED";
}

function commandResult(value: unknown): ClientCommandResult {
  if (!exactObject(value, COMMAND_ROW_KEYS)
    || !isCanonicalUuid(String(value.client_id))
    || typeof value.name !== "string" || !STATUS.has(String(value.status))
    || !(value.primary_account_owner_membership_id === null
      || isCanonicalUuid(String(value.primary_account_owner_membership_id)))
    || !validTimestamp(value.updated_at)
    || typeof value.replayed !== "boolean") {
    throw new ApplicationQueryError("client command");
  }
  return {
    clientId: value.client_id as string,
    name: value.name,
    status: value.status as ClientCommandResult["status"],
    primaryAccountOwnerMembershipId:
      value.primary_account_owner_membership_id as string | null,
    updatedAt: value.updated_at,
    replayed: value.replayed,
  };
}

export async function executeClientCommand(
  rpcName: "create_client" | "update_client_identity"
    | "set_client_account_owner" | "archive_client" | "restore_client",
  args: Record<string, unknown>,
): Promise<ClientCommandResult> {
  const { supabase, organizationId } = await getCurrentContext();
  const result = await (supabase as unknown as RpcClient).rpc(rpcName, {
    p_org_id: organizationId,
    ...args,
  });
  if (result.error) throw result.error;
  if (!Array.isArray(result.data) || result.data.length !== 1) {
    throw new ApplicationQueryError("client command");
  }
  return commandResult(result.data[0]);
}

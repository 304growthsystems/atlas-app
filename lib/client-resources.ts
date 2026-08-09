import "server-only";

import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError, requireQueryArrayData } from "@/lib/query";
import { isCanonicalUuid } from "@/lib/validation";

export const clientContactPurposes = [
  "primary", "billing", "service", "advertising",
] as const;
export const clientLocationPurposes = [
  "primary", "billing", "mailing", "service",
] as const;

export type ClientContactPurpose = typeof clientContactPurposes[number];
export type ClientLocationPurpose = typeof clientLocationPurposes[number];

export type ClientContactRow = {
  contactId: string;
  name: string;
  email: string | null;
  phone: string | null;
  purposes: ClientContactPurpose[];
  isPrimary: boolean;
  canEdit: boolean;
  canDelete: boolean;
};

export type ClientLocationRow = {
  locationId: string;
  addressLine1: string;
  addressLine2: string | null;
  city: string;
  state: string;
  postalCode: string;
  purposes: ClientLocationPurpose[];
  isPrimary: boolean;
  canEdit: boolean;
  canDelete: boolean;
};

export type ClientContactCommandResult = {
  contactId: string;
  status: "active" | "archived";
  purposes: ClientContactPurpose[];
  isPrimary: boolean;
  updatedAt: string;
  replayed: boolean;
};

export type ClientLocationCommandResult = {
  locationId: string;
  status: "active" | "archived";
  purposes: ClientLocationPurpose[];
  isPrimary: boolean;
  updatedAt: string;
  replayed: boolean;
};

export type ClientResourceCommandFailure =
  | "NOT_AUTHORIZED"
  | "CLIENT_CONTACT_INVALID_INPUT"
  | "CLIENT_CONTACT_INVALID_EMAIL"
  | "CLIENT_CONTACT_INVALID_PHONE"
  | "CLIENT_CONTACT_PURPOSE_INVALID"
  | "CLIENT_CONTACT_PRIMARY_COMMAND_REQUIRED"
  | "CLIENT_CONTACT_CLIENT_NOT_ACTIVE"
  | "CLIENT_CONTACT_NOT_FOUND"
  | "CLIENT_CONTACT_PRIMARY_CONFLICT"
  | "CLIENT_CONTACT_PRIMARY_COMPATIBILITY_BLOCK"
  | "CLIENT_CONTACT_PRIMARY_ARCHIVE_BLOCK"
  | "CLIENT_CONTACT_OPERATION_CONFLICT"
  | "CLIENT_CONTACT_NO_CHANGE"
  | "CLIENT_LOCATION_INVALID_INPUT"
  | "CLIENT_LOCATION_PURPOSE_INVALID"
  | "CLIENT_LOCATION_PRIMARY_COMMAND_REQUIRED"
  | "CLIENT_LOCATION_CLIENT_NOT_ACTIVE"
  | "CLIENT_LOCATION_NOT_FOUND"
  | "CLIENT_LOCATION_PRIMARY_CONFLICT"
  | "CLIENT_LOCATION_PRIMARY_COMPATIBILITY_BLOCK"
  | "CLIENT_LOCATION_PRIMARY_ARCHIVE_BLOCK"
  | "CLIENT_LOCATION_OPERATION_CONFLICT"
  | "CLIENT_LOCATION_NO_CHANGE"
  | "CLIENT_RESOURCE_COMMAND_FAILED";

type RpcClient = {
  rpc: (name: string, args: Record<string, unknown>) => PromiseLike<{
    data: unknown;
    error: unknown;
  }>;
};

const CONTACT_ROW_KEYS = [
  "contact_id", "name", "email", "phone", "purposes", "is_primary",
  "can_edit", "can_delete",
] as const;
const LOCATION_ROW_KEYS = [
  "location_id", "address_line_1", "address_line_2", "city", "state",
  "postal_code", "purposes", "is_primary", "can_edit", "can_delete",
] as const;
const CONTACT_COMMAND_KEYS = [
  "contact_id", "status", "purposes", "is_primary", "updated_at", "replayed",
] as const;
const LOCATION_COMMAND_KEYS = [
  "location_id", "status", "purposes", "is_primary", "updated_at", "replayed",
] as const;
const CONTACT_PURPOSES = new Set<string>(clientContactPurposes);
const LOCATION_PURPOSES = new Set<string>(clientLocationPurposes);
const STATUS = new Set(["active", "archived"]);

function exactObject(
  value: unknown,
  keys: readonly string[],
): value is Record<string, unknown> {
  return value !== null && typeof value === "object" && !Array.isArray(value)
    && Object.keys(value).length === keys.length
    && keys.every((key) => Object.hasOwn(value, key));
}

function validPurposeArray<T extends string>(
  value: unknown,
  taxonomy: Set<string>,
): value is T[] {
  return Array.isArray(value) && value.length <= taxonomy.size
    && value.every((purpose) => typeof purpose === "string" && taxonomy.has(purpose))
    && new Set(value).size === value.length;
}

function validTimestamp(value: unknown): value is string {
  return typeof value === "string" && Number.isFinite(Date.parse(value));
}

function nullableBoundedText(value: unknown, maximum: number): boolean {
  return value === null || (typeof value === "string" && value.length <= maximum);
}

function contactRow(value: unknown): ClientContactRow {
  if (!exactObject(value, CONTACT_ROW_KEYS)
    || !isCanonicalUuid(value.contact_id)
    || typeof value.name !== "string" || value.name.length < 1 || value.name.length > 160
    || !nullableBoundedText(value.email, 254)
    || !nullableBoundedText(value.phone, 40)
    || !validPurposeArray<ClientContactPurpose>(value.purposes, CONTACT_PURPOSES)
    || typeof value.is_primary !== "boolean"
    || typeof value.can_edit !== "boolean" || typeof value.can_delete !== "boolean") {
    throw new ApplicationQueryError("client contacts");
  }
  return {
    contactId: value.contact_id,
    name: value.name,
    email: value.email as string | null,
    phone: value.phone as string | null,
    purposes: value.purposes,
    isPrimary: value.is_primary,
    canEdit: value.can_edit,
    canDelete: value.can_delete,
  };
}

function locationRow(value: unknown): ClientLocationRow {
  if (!exactObject(value, LOCATION_ROW_KEYS)
    || !isCanonicalUuid(value.location_id)
    || typeof value.address_line_1 !== "string" || value.address_line_1.length < 1
    || value.address_line_1.length > 200
    || !nullableBoundedText(value.address_line_2, 200)
    || typeof value.city !== "string" || value.city.length < 1 || value.city.length > 100
    || typeof value.state !== "string" || value.state.length < 1 || value.state.length > 100
    || typeof value.postal_code !== "string" || value.postal_code.length < 1
    || value.postal_code.length > 20
    || !validPurposeArray<ClientLocationPurpose>(value.purposes, LOCATION_PURPOSES)
    || typeof value.is_primary !== "boolean"
    || typeof value.can_edit !== "boolean" || typeof value.can_delete !== "boolean") {
    throw new ApplicationQueryError("client locations");
  }
  return {
    locationId: value.location_id,
    addressLine1: value.address_line_1,
    addressLine2: value.address_line_2 as string | null,
    city: value.city,
    state: value.state,
    postalCode: value.postal_code,
    purposes: value.purposes,
    isPrimary: value.is_primary,
    canEdit: value.can_edit,
    canDelete: value.can_delete,
  };
}

function validateLoaderInput(clientId: string, limit: number, label: string): void {
  if (!isCanonicalUuid(clientId)
    || !Number.isSafeInteger(limit) || limit < 1 || limit > 200) {
    throw new ApplicationQueryError(label);
  }
}

export async function loadClientContacts(
  clientId: string,
  limit = 100,
): Promise<ClientContactRow[]> {
  validateLoaderInput(clientId, limit, "client contacts");
  const { supabase, organizationId } = await getCurrentContext();
  const rows = requireQueryArrayData(
    "client contacts",
    await (supabase as unknown as RpcClient).rpc("get_client_contacts", {
      p_org_id: organizationId,
      p_client_id: clientId,
      p_limit: limit,
    }),
    limit,
  );
  return rows.map(contactRow);
}

export async function loadClientLocations(
  clientId: string,
  limit = 100,
): Promise<ClientLocationRow[]> {
  validateLoaderInput(clientId, limit, "client locations");
  const { supabase, organizationId } = await getCurrentContext();
  const rows = requireQueryArrayData(
    "client locations",
    await (supabase as unknown as RpcClient).rpc("get_client_locations", {
      p_org_id: organizationId,
      p_client_id: clientId,
      p_limit: limit,
    }),
    limit,
  );
  return rows.map(locationRow);
}

function contactCommandResult(value: unknown): ClientContactCommandResult {
  if (!exactObject(value, CONTACT_COMMAND_KEYS)
    || !isCanonicalUuid(value.contact_id) || !STATUS.has(String(value.status))
    || !validPurposeArray<ClientContactPurpose>(value.purposes, CONTACT_PURPOSES)
    || typeof value.is_primary !== "boolean" || !validTimestamp(value.updated_at)
    || typeof value.replayed !== "boolean") {
    throw new ApplicationQueryError("client contact command");
  }
  return {
    contactId: value.contact_id,
    status: value.status as ClientContactCommandResult["status"],
    purposes: value.purposes,
    isPrimary: value.is_primary,
    updatedAt: value.updated_at,
    replayed: value.replayed,
  };
}

function locationCommandResult(value: unknown): ClientLocationCommandResult {
  if (!exactObject(value, LOCATION_COMMAND_KEYS)
    || !isCanonicalUuid(value.location_id) || !STATUS.has(String(value.status))
    || !validPurposeArray<ClientLocationPurpose>(value.purposes, LOCATION_PURPOSES)
    || typeof value.is_primary !== "boolean" || !validTimestamp(value.updated_at)
    || typeof value.replayed !== "boolean") {
    throw new ApplicationQueryError("client location command");
  }
  return {
    locationId: value.location_id,
    status: value.status as ClientLocationCommandResult["status"],
    purposes: value.purposes,
    isPrimary: value.is_primary,
    updatedAt: value.updated_at,
    replayed: value.replayed,
  };
}

type ContactCommand = "create_client_contact" | "update_client_contact"
  | "add_client_contact_purpose" | "remove_client_contact_purpose"
  | "set_client_primary_contact" | "archive_client_contact";
type LocationCommand = "create_client_location" | "update_client_location"
  | "add_client_location_purpose" | "remove_client_location_purpose"
  | "set_client_primary_location" | "archive_client_location";

async function executeResourceCommand(
  rpcName: ContactCommand | LocationCommand,
  args: Record<string, unknown>,
): Promise<unknown> {
  const { supabase, organizationId } = await getCurrentContext();
  const result = await (supabase as unknown as RpcClient).rpc(rpcName, {
    p_org_id: organizationId,
    ...args,
  });
  if (result.error) throw result.error;
  if (!Array.isArray(result.data) || result.data.length !== 1) {
    throw new ApplicationQueryError("client resource command");
  }
  return result.data[0];
}

export async function executeClientContactCommand(
  rpcName: ContactCommand,
  args: Record<string, unknown>,
): Promise<ClientContactCommandResult> {
  return contactCommandResult(await executeResourceCommand(rpcName, args));
}

export async function executeClientLocationCommand(
  rpcName: LocationCommand,
  args: Record<string, unknown>,
): Promise<ClientLocationCommandResult> {
  return locationCommandResult(await executeResourceCommand(rpcName, args));
}

export function clientResourceCommandFailure(
  error: unknown,
): ClientResourceCommandFailure {
  const message = typeof error === "object" && error !== null && "message" in error
    ? String(error.message) : "";
  for (const token of [
    "CLIENT_CONTACT_PRIMARY_COMMAND_REQUIRED",
    "CLIENT_CONTACT_PRIMARY_COMPATIBILITY_BLOCK",
    "CLIENT_CONTACT_PRIMARY_ARCHIVE_BLOCK",
    "CLIENT_CONTACT_OPERATION_CONFLICT",
    "CLIENT_CONTACT_CLIENT_NOT_ACTIVE",
    "CLIENT_CONTACT_PRIMARY_CONFLICT",
    "CLIENT_CONTACT_PURPOSE_INVALID",
    "CLIENT_CONTACT_INVALID_EMAIL",
    "CLIENT_CONTACT_INVALID_PHONE",
    "CLIENT_CONTACT_INVALID_INPUT",
    "CLIENT_CONTACT_NOT_FOUND",
    "CLIENT_CONTACT_NO_CHANGE",
    "CLIENT_LOCATION_PRIMARY_COMMAND_REQUIRED",
    "CLIENT_LOCATION_PRIMARY_COMPATIBILITY_BLOCK",
    "CLIENT_LOCATION_PRIMARY_ARCHIVE_BLOCK",
    "CLIENT_LOCATION_OPERATION_CONFLICT",
    "CLIENT_LOCATION_CLIENT_NOT_ACTIVE",
    "CLIENT_LOCATION_PRIMARY_CONFLICT",
    "CLIENT_LOCATION_PURPOSE_INVALID",
    "CLIENT_LOCATION_INVALID_INPUT",
    "CLIENT_LOCATION_NOT_FOUND",
    "CLIENT_LOCATION_NO_CHANGE",
    "NOT_AUTHORIZED",
  ] as const) {
    if (message.includes(token)) return token;
  }
  return "CLIENT_RESOURCE_COMMAND_FAILED";
}

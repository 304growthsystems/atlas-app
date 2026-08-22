import "server-only";

import { cache } from "react";

import { createClient } from "@/lib/supabase/server";
import { hasExactOwnDataKeys } from "@/lib/validation";

const MANAGED_KEY = /^msp1_[0-9a-f]{64}$/;
const SAFE_NAME_UNITS = 160;
const UNSAFE_PRESENTATION = /[<>\u0000-\u001f\u007f-\u009f]|\p{Cf}/u;
const UUID_IN_TEXT = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/iu;
const INTERNAL_TOKEN = /(?:msp1_[0-9a-f]{64}|org1_[0-9a-f]{64}|[0-9a-f]{64}|organization_id|membership_id|relationship_id|assignment_id|operation_id|storage\/)/iu;

export const MANAGED_SERVICE_SCOPES = [
  "client_core",
  "sales",
  "service_delivery",
  "client_requests",
  "reporting",
  "financial_read",
] as const;

export const MANAGED_EFFECTIVE_ROLES = [
  "administrator",
  "sales_manager",
  "salesperson",
  "designer",
  "finance",
] as const;

export type ManagedServiceScope = typeof MANAGED_SERVICE_SCOPES[number];
export type ManagedEffectiveRole = typeof MANAGED_EFFECTIVE_ROLES[number];

type RpcClient = {
  rpc: (name: string, args?: Record<string, unknown>) => PromiseLike<{
    data: unknown;
    error: unknown;
  }>;
};

export class ManagedServiceQueryError extends Error {
  constructor() {
    super("MANAGED_SERVICE_QUERY_FAILED");
    this.name = "ManagedServiceQueryError";
  }
}

export type ManagedServiceContext = {
  providerName: string;
  clientName: string;
  effectiveRole: ManagedEffectiveRole;
  scopes: readonly ManagedServiceScope[];
};

export type ManagedRelationship = {
  perspective: "provider" | "client";
  relationshipKey: string;
  counterpartName: string;
  status: "active" | "revoked";
  version: number;
  scopes: ManagedServiceScope[];
};

export type ManagedOperatorCandidate = {
  operatorKey: string;
  displayName: string;
  providerRole: string;
};

export type ManagedOperatorAssignment = {
  assignmentKey: string;
  displayName: string;
  effectiveRole: ManagedEffectiveRole;
  scopes: ManagedServiceScope[];
  status: "active" | "revoked";
  version: number;
};

function safeName(value: unknown, fallback: string): string {
  if (typeof value !== "string") return fallback;
  const normalized = value.normalize("NFKC").trim();
  return [...normalized].length >= 1
    && [...normalized].length <= SAFE_NAME_UNITS
    && !UNSAFE_PRESENTATION.test(normalized)
    && !UUID_IN_TEXT.test(normalized)
    && !INTERNAL_TOKEN.test(normalized)
    && !normalized.includes("@")
    ? normalized
    : fallback;
}

function scopes(value: unknown): ManagedServiceScope[] {
  if (!Array.isArray(value) || value.length > MANAGED_SERVICE_SCOPES.length) {
    throw new ManagedServiceQueryError();
  }
  const unique = new Set(value);
  if (unique.size !== value.length
    || value.some((scope) => typeof scope !== "string"
      || !(MANAGED_SERVICE_SCOPES as readonly string[]).includes(scope))) {
    throw new ManagedServiceQueryError();
  }
  return [...value] as ManagedServiceScope[];
}

function exactRows(result: { data: unknown; error: unknown }, maximum: number): unknown[] {
  if (result.error || !Array.isArray(result.data) || result.data.length > maximum) {
    throw new ManagedServiceQueryError();
  }
  return result.data;
}

function version(value: unknown): number {
  if (typeof value !== "number" || !Number.isSafeInteger(value) || value < 1) {
    throw new ManagedServiceQueryError();
  }
  return value;
}

export async function loadCurrentManagedServiceContext(
  supabase: RpcClient,
): Promise<ManagedServiceContext | null> {
  const rows = exactRows(await supabase.rpc("get_current_managed_service_context"), 1);
  if (rows.length === 0) return null;
  const row = rows[0];
  if (!hasExactOwnDataKeys(row, [
    "provider_name", "client_name", "effective_role", "scopes",
  ])
    || typeof row.effective_role !== "string"
    || !(MANAGED_EFFECTIVE_ROLES as readonly string[]).includes(row.effective_role)) {
    throw new ManagedServiceQueryError();
  }
  return {
    providerName: safeName(row.provider_name, "Service provider"),
    clientName: safeName(row.client_name, "Managed client"),
    effectiveRole: row.effective_role as ManagedEffectiveRole,
    scopes: scopes(row.scopes),
  };
}

export const loadSelectedManagedServiceContext = cache(async () => {
  const supabase = await createClient();
  return loadCurrentManagedServiceContext(supabase as unknown as RpcClient);
});

export async function loadManagedRelationships(
  supabase: RpcClient,
): Promise<ManagedRelationship[]> {
  const [providerRows, clientRows] = await Promise.all([
    supabase.rpc("get_provider_managed_relationships"),
    supabase.rpc("get_client_managed_relationships"),
  ]);
  const rows = [
    ...exactRows(providerRows, 200).map((row) => ({ row, perspective: "provider" as const })),
    ...exactRows(clientRows, 200).map((row) => ({ row, perspective: "client" as const })),
  ];
  if (rows.length > 200) throw new ManagedServiceQueryError();
  return rows.map(({ row, perspective }, index) => {
    const nameKey = perspective === "provider" ? "client_name" : "provider_name";
    if (!hasExactOwnDataKeys(row, [
      "relationship_key", nameKey, "relationship_status", "scopes",
      "relationship_version",
    ])
      || typeof row.relationship_key !== "string"
      || !MANAGED_KEY.test(row.relationship_key)
      || (row.relationship_status !== "active" && row.relationship_status !== "revoked")) {
      throw new ManagedServiceQueryError();
    }
    return {
      perspective,
      relationshipKey: row.relationship_key,
      counterpartName: safeName(row[nameKey], `Organization ${index + 1}`),
      status: row.relationship_status,
      version: version(row.relationship_version),
      scopes: scopes(row.scopes),
    };
  });
}

export async function loadManagedOperatorCandidates(
  supabase: RpcClient,
  relationshipKey: string,
): Promise<ManagedOperatorCandidate[]> {
  if (!MANAGED_KEY.test(relationshipKey)) throw new ManagedServiceQueryError();
  const rows = exactRows(await supabase.rpc("get_provider_managed_operator_candidates", {
    p_relationship_key: relationshipKey,
  }), 500);
  return rows.map((row, index) => {
    if (!hasExactOwnDataKeys(row, ["operator_key", "operator_name", "provider_role"])
      || typeof row.operator_key !== "string"
      || !MANAGED_KEY.test(row.operator_key)
      || typeof row.provider_role !== "string") {
      throw new ManagedServiceQueryError();
    }
    return {
      operatorKey: row.operator_key,
      displayName: safeName(row.operator_name, `Operator ${index + 1}`),
      providerRole: row.provider_role,
    };
  });
}

export async function loadManagedOperatorAssignments(
  supabase: RpcClient,
  relationshipKey: string,
): Promise<ManagedOperatorAssignment[]> {
  if (!MANAGED_KEY.test(relationshipKey)) throw new ManagedServiceQueryError();
  const rows = exactRows(await supabase.rpc("get_provider_managed_operator_assignments", {
    p_relationship_key: relationshipKey,
  }), 500);
  return rows.map((row, index) => {
    if (!hasExactOwnDataKeys(row, [
      "assignment_key", "operator_name", "effective_role", "scopes",
      "assignment_status", "assignment_version",
    ])
      || typeof row.assignment_key !== "string"
      || !MANAGED_KEY.test(row.assignment_key)
      || typeof row.effective_role !== "string"
      || !(MANAGED_EFFECTIVE_ROLES as readonly string[]).includes(row.effective_role)
      || (row.assignment_status !== "active" && row.assignment_status !== "revoked")) {
      throw new ManagedServiceQueryError();
    }
    return {
      assignmentKey: row.assignment_key,
      displayName: safeName(row.operator_name, `Operator ${index + 1}`),
      effectiveRole: row.effective_role as ManagedEffectiveRole,
      scopes: scopes(row.scopes),
      status: row.assignment_status,
      version: version(row.assignment_version),
    };
  });
}

export function managedScopeLabel(scope: ManagedServiceScope): string {
  switch (scope) {
    case "client_core": return "Client Core";
    case "sales": return "Sales and Opportunities";
    case "service_delivery": return "Service Delivery";
    case "client_requests": return "Client Requests";
    case "reporting": return "Reporting";
    case "financial_read": return "Financial read access";
  }
}

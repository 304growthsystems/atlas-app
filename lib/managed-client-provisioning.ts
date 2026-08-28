import "server-only";

import { hasExactOwnDataKeys } from "@/lib/validation";

const PROVISIONING_KEY = /^mcp1_[0-9a-f]{64}$/u;
const SAFE_TEXT = /^[^<>\u0000-\u001f\u007f-\u009f]+$/u;
const UUID = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/iu;

export const MANAGED_CLIENT_MODULES = [
  "atlas_core", "client_operations", "sales", "client_requests", "reporting",
] as const;

export type ManagedClientModule = typeof MANAGED_CLIENT_MODULES[number];

export type ManagedClientProvisioningCandidate = {
  key: string;
  name: string;
};

export type ManagedClientOperatorCandidate = ManagedClientProvisioningCandidate & {
  role: string;
};

export type ManagedClientProvisioningWorkspace = {
  providerName: string;
  organizations: ManagedClientProvisioningCandidate[];
  operators: ManagedClientOperatorCandidate[];
};

type RpcClient = {
  rpc: (name: string, args?: Record<string, unknown>) => PromiseLike<{
    data: unknown;
    error: unknown;
  }>;
};

export class ManagedClientProvisioningQueryError extends Error {
  constructor() {
    super("MANAGED_CLIENT_PROVISIONING_QUERY_FAILED");
    this.name = "ManagedClientProvisioningQueryError";
  }
}

function safeName(value: unknown, fallback: string): string {
  if (typeof value !== "string") return fallback;
  const normalized = value.normalize("NFKC").trim();
  return [...normalized].length >= 1
    && [...normalized].length <= 160
    && SAFE_TEXT.test(normalized)
    && !UUID.test(normalized)
    && !normalized.includes("@")
    ? normalized
    : fallback;
}

function rows(result: { data: unknown; error: unknown }, limit: number): unknown[] {
  if (result.error || !Array.isArray(result.data) || result.data.length > limit) {
    throw new ManagedClientProvisioningQueryError();
  }
  return result.data;
}

export async function loadManagedClientProvisioningWorkspace(
  supabase: RpcClient,
): Promise<ManagedClientProvisioningWorkspace | null> {
  const [contextResult, organizationsResult, operatorsResult] = await Promise.all([
    supabase.rpc("get_managed_client_provisioning_context"),
    supabase.rpc("get_managed_client_provisioning_organization_candidates"),
    supabase.rpc("get_managed_client_provisioning_operator_candidates"),
  ]);
  if (contextResult.error) return null;
  const contextRows = rows(contextResult, 1);
  if (contextRows.length !== 1
    || !hasExactOwnDataKeys(contextRows[0], ["provider_name"])) {
    throw new ManagedClientProvisioningQueryError();
  }
  const organizationRows = rows(organizationsResult, 200);
  const operatorRows = rows(operatorsResult, 200);
  return {
    providerName: safeName(contextRows[0].provider_name, "Service provider"),
    organizations: organizationRows.map((row, index) => {
      if (!hasExactOwnDataKeys(row, ["organization_key", "organization_name"])
        || typeof row.organization_key !== "string"
        || !PROVISIONING_KEY.test(row.organization_key)) {
        throw new ManagedClientProvisioningQueryError();
      }
      return { key: row.organization_key, name: safeName(row.organization_name, `Eligible Organization ${index + 1}`) };
    }),
    operators: operatorRows.map((row, index) => {
      if (!hasExactOwnDataKeys(row, ["operator_key", "operator_name", "provider_role"])
        || typeof row.operator_key !== "string"
        || !PROVISIONING_KEY.test(row.operator_key)
        || typeof row.provider_role !== "string") {
        throw new ManagedClientProvisioningQueryError();
      }
      return {
        key: row.operator_key,
        name: safeName(row.operator_name, `Provider operator ${index + 1}`),
        role: row.provider_role,
      };
    }),
  };
}

export function managedClientModuleLabel(module: ManagedClientModule): string {
  return ({
    atlas_core: "Atlas Core",
    client_operations: "Client Operations / Service Delivery",
    sales: "Sales",
    client_requests: "Client Requests",
    reporting: "Reporting",
  } as const)[module];
}

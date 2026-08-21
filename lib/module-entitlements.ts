import "server-only";

import { cache } from "react";

import { getCurrentContext } from "@/lib/auth";

const ROW_KEYS = ["client_operations_enabled", "direct_mail_enabled"] as const;

export type WorkspaceModuleAccess = {
  clientOperations: boolean;
  directMail: boolean;
};

export class ModuleAccessError extends Error {
  constructor() {
    super("Workspace module access could not be loaded.");
    this.name = "ModuleAccessError";
  }
}

function parseModuleAccess(value: unknown): WorkspaceModuleAccess {
  if (typeof value !== "object" || value === null || Array.isArray(value)) {
    throw new ModuleAccessError();
  }
  const keys = Object.keys(value);
  const row = value as Record<string, unknown>;
  if (keys.length !== ROW_KEYS.length
    || keys[0] !== ROW_KEYS[0]
    || keys[1] !== ROW_KEYS[1]
    || typeof row.client_operations_enabled !== "boolean"
    || typeof row.direct_mail_enabled !== "boolean") {
    throw new ModuleAccessError();
  }
  return {
    clientOperations: row.client_operations_enabled,
    directMail: row.direct_mail_enabled,
  };
}

export const loadWorkspaceModuleAccess = cache(
  async (): Promise<WorkspaceModuleAccess> => {
    try {
      const { supabase, organizationId } = await getCurrentContext();
      const result = await (supabase as unknown as {
        rpc: (name: string, input: Record<string, unknown>) => Promise<{
          data: unknown;
          error: unknown;
        }>;
      }).rpc("get_selected_organization_module_access", {
        p_org_id: organizationId,
      });
      if (result.error || !Array.isArray(result.data) || result.data.length !== 1) {
        throw new ModuleAccessError();
      }
      return parseModuleAccess(result.data[0]);
    } catch (error) {
      if (error instanceof ModuleAccessError) throw error;
      throw new ModuleAccessError();
    }
  },
);

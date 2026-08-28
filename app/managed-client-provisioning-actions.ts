"use server";

import { revalidatePath } from "next/cache";

import {
  MANAGED_CLIENT_MODULES,
  type ManagedClientModule,
  type ManagedClientOperatorCandidate,
  type ManagedClientProvisioningCandidate,
} from "@/lib/managed-client-provisioning";
import {
  MANAGED_EFFECTIVE_ROLES,
  MANAGED_SERVICE_SCOPES,
  type ManagedEffectiveRole,
  type ManagedServiceScope,
} from "@/lib/managed-service";
import { createClient } from "@/lib/supabase/server";
import { hasExactOwnDataKeys, isCanonicalUuid, type ActionState } from "@/lib/validation";

const TIMEZONE = /^[A-Za-z_+\-/]{1,100}$/u;
const EMAIL = /^[^\s@]+@[^\s@]+$/u;
const PROVISIONING_KEY = /^mcp1_[0-9a-f]{64}$/u;

function selected<T>(value: FormDataEntryValue | null, values: readonly T[]): T | null {
  if (typeof value !== "string" || !/^\d{1,3}$/u.test(value)) return null;
  return values[Number(value)] ?? null;
}

function selectedValues<T extends string>(
  formData: FormData,
  name: string,
  allowed: readonly T[],
): T[] | null {
  const values = formData.getAll(name);
  if (values.length < 1 || values.length > allowed.length || new Set(values).size !== values.length
    || values.some((value) => typeof value !== "string" || !allowed.includes(value as T))) {
    return null;
  }
  return values as T[];
}

function safeMessage(error: unknown): string {
  const message = typeof error === "object" && error !== null && "message" in error
    ? String(error.message)
    : "";
  if (message === "MANAGED_CLIENT_PROVISIONING_STALE") {
    return "That Organization changed or is no longer eligible. Refresh and try again.";
  }
  if (message === "MANAGED_CLIENT_PROVISIONING_CONFLICT") {
    return "This request no longer matches the original provisioning action. Refresh and try again.";
  }
  if (message === "MANAGED_CLIENT_PROVISIONING_SCOPE_CONFLICT") {
    return "Assignment and relationship scopes must stay within the selected modules.";
  }
  return "Managed Client provisioning could not be completed. Refresh and try again.";
}

function logFailure(error: unknown): void {
  const code = typeof error === "object" && error !== null && "code" in error
    && /^[A-Z0-9_]{1,20}$/u.test(String(error.code))
    ? String(error.code)
    : "UNEXPECTED";
  console.error("Managed Client provisioning failed", { code });
}

export async function provisionManagedClient(
  operationId: string,
  organizations: readonly ManagedClientProvisioningCandidate[],
  operators: readonly ManagedClientOperatorCandidate[],
  _: ActionState,
  formData: FormData,
): Promise<ActionState> {
  const mode = formData.get("mode");
  const organization = selected(formData.get("organizationIndex"), organizations);
  const operator = selected(formData.get("operatorIndex"), operators);
  const rawName = formData.get("organizationName");
  const timezone = formData.get("timezone");
  const ownerEmail = formData.get("ownerEmail");
  const effectiveRole = formData.get("effectiveRole");
  const modules = selectedValues(formData, "module", MANAGED_CLIENT_MODULES);
  const relationshipScopes = selectedValues(formData, "relationshipScope", MANAGED_SERVICE_SCOPES);
  const assignmentScopes = selectedValues(formData, "assignmentScope", MANAGED_SERVICE_SCOPES);
  const organizationName = mode === "existing" ? organization?.name : rawName;

  if (!isCanonicalUuid(operationId) || operationId !== operationId.toLowerCase()
    || (mode !== "create" && mode !== "existing")
    || (mode === "existing" && !organization)
    || typeof organizationName !== "string"
    || [...organizationName.normalize("NFKC").trim()].length < 1
    || [...organizationName.normalize("NFKC").trim()].length > 160
    || typeof timezone !== "string" || !TIMEZONE.test(timezone)
    || typeof ownerEmail !== "string" || ownerEmail.length > 320 || !EMAIL.test(ownerEmail)
    || !operator || typeof effectiveRole !== "string"
    || !(MANAGED_EFFECTIVE_ROLES as readonly string[]).includes(effectiveRole)
    || !modules || !relationshipScopes || !assignmentScopes) {
    return { message: "Review the managed Client provisioning details." };
  }

  try {
    const supabase = await createClient();
    const result = await (supabase as unknown as {
      rpc: (name: string, args: Record<string, unknown>) => Promise<{
        data: unknown;
        error: unknown;
      }>;
    }).rpc("provision_managed_client", {
      p_mode: mode,
      p_existing_organization_key: mode === "existing" ? organization?.key : null,
      p_organization_name: organizationName.normalize("NFKC").trim(),
      p_timezone: timezone,
      p_modules: modules as ManagedClientModule[],
      p_relationship_scopes: relationshipScopes as ManagedServiceScope[],
      p_operator_key: operator.key,
      p_effective_role: effectiveRole as ManagedEffectiveRole,
      p_assignment_scopes: assignmentScopes as ManagedServiceScope[],
      p_initial_owner_email: ownerEmail.normalize("NFKC").trim().toLowerCase(),
      p_operation_id: operationId,
    });
    if (result.error || !Array.isArray(result.data) || result.data.length !== 1
      || !hasExactOwnDataKeys(result.data[0], [
        "client_key", "client_name", "relationship_status", "replayed",
      ])
      || typeof result.data[0].client_key !== "string"
      || !PROVISIONING_KEY.test(result.data[0].client_key)
      || typeof result.data[0].client_name !== "string"
      || result.data[0].relationship_status !== "active"
      || typeof result.data[0].replayed !== "boolean") {
      logFailure(result.error);
      return { message: safeMessage(result.error) };
    }
    revalidatePath("/managed-clients");
    return {
      success: true,
      message: `${result.data[0].client_name} is provisioned. The initial Owner invitation is prepared but no email was sent.`,
    };
  } catch (error) {
    logFailure(error);
    return { message: safeMessage(error) };
  }
}

"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";

import {
  MANAGED_EFFECTIVE_ROLES,
  MANAGED_SERVICE_SCOPES,
  type ManagedEffectiveRole,
  type ManagedServiceScope,
} from "@/lib/managed-service";
import { createClient } from "@/lib/supabase/server";
import type { ActionState } from "@/lib/validation";
import { isCanonicalUuid } from "@/lib/validation";

const MANAGED_KEY = /^msp1_[0-9a-f]{64}$/;

type RpcResult = { data: unknown; error: unknown };

function safeFailure(error: unknown): string {
  const message = typeof error === "object" && error !== null && "message" in error
    ? String(error.message)
    : "";
  if (message === "MANAGED_SERVICE_STALE_VERSION") {
    return "This managed-service record changed. Refresh and try again.";
  }
  if (message === "MANAGED_SERVICE_OPERATION_CONFLICT") {
    return "This action no longer matches the original request. Refresh and try again.";
  }
  if (message === "MANAGED_SERVICE_SCOPE_NOT_PERMITTED") {
    return "Choose only scopes granted by this managed-service relationship.";
  }
  return "The managed-service action could not be completed. Refresh and try again.";
}

function logFailure(operation: string, error: unknown): void {
  const code = typeof error === "object" && error !== null && "code" in error
    && /^[A-Z0-9_]{1,20}$/u.test(String(error.code))
    ? String(error.code)
    : "UNEXPECTED";
  console.error(`${operation} failed`, { code });
}

async function rpc(name: string, args: Record<string, unknown>): Promise<RpcResult> {
  const supabase = await createClient();
  return (supabase as unknown as {
    rpc: (rpcName: string, input: Record<string, unknown>) => Promise<RpcResult>;
  }).rpc(name, args);
}

function formScopes(formData: FormData): ManagedServiceScope[] | null {
  const submitted = formData.getAll("scope");
  if (submitted.length < 1 || submitted.length > MANAGED_SERVICE_SCOPES.length) return null;
  if (new Set(submitted).size !== submitted.length
    || submitted.some((value) => typeof value !== "string"
      || !(MANAGED_SERVICE_SCOPES as readonly string[]).includes(value))) {
    return null;
  }
  return submitted as ManagedServiceScope[];
}

function formRole(formData: FormData): ManagedEffectiveRole | null {
  const role = formData.get("effectiveRole");
  return typeof role === "string"
    && (MANAGED_EFFECTIVE_ROLES as readonly string[]).includes(role)
    ? role as ManagedEffectiveRole
    : null;
}

export async function enterManagedClient(
  _: ActionState,
  formData: FormData,
): Promise<ActionState> {
  const managedOrganizationKey = formData.get("managedOrganizationKey");
  if (typeof managedOrganizationKey !== "string" || !MANAGED_KEY.test(managedOrganizationKey)) {
    return { message: "Select a valid managed client." };
  }
  try {
    const result = await rpc("set_active_managed_organization_by_key", {
      p_assignment_key: managedOrganizationKey,
    });
    if (result.error || result.data !== true) {
      logFailure("Managed client selection", result.error);
      return { message: safeFailure(result.error) };
    }
  } catch (error) {
    logFailure("Managed client selection", error);
    return { message: safeFailure(error) };
  }
  revalidatePath("/", "layout");
  redirect("/dashboard");
}

export async function returnToProviderWorkspace(): Promise<void> {
  let returned = false;
  try {
    const result = await rpc("return_to_managed_service_provider", {});
    returned = !result.error && result.data === true;
    if (!returned) {
      logFailure("Managed client exit", result.error);
    }
  } catch (error) {
    logFailure("Managed client exit", error);
  }
  if (!returned) redirect("/organizations/select");
  revalidatePath("/", "layout");
  redirect("/managed-clients");
}

export async function assignManagedServiceOperator(
  operationId: string,
  relationshipKey: string,
  expectedVersion: number,
  operatorKeys: readonly string[],
  _: ActionState,
  formData: FormData,
): Promise<ActionState> {
  const operatorIndex = formData.get("operatorIndex");
  const parsedIndex = typeof operatorIndex === "string" && /^\d{1,3}$/u.test(operatorIndex)
    ? Number(operatorIndex)
    : -1;
  const operatorKey = operatorKeys[parsedIndex];
  const effectiveRole = formRole(formData);
  const scopes = formScopes(formData);
  if (!isCanonicalUuid(operationId)
    || operationId !== operationId.toLowerCase()
    || !MANAGED_KEY.test(relationshipKey)
    || !Number.isSafeInteger(expectedVersion)
    || expectedVersion < 1
    || operatorKeys.length < 1
    || operatorKeys.length > 500
    || operatorKeys.some((key) => !MANAGED_KEY.test(key))
    || typeof operatorKey !== "string"
    || !MANAGED_KEY.test(operatorKey)
    || !effectiveRole
    || !scopes) {
    return { message: "Review the operator assignment details." };
  }
  try {
    const result = await rpc("assign_managed_service_operator", {
      p_relationship_key: relationshipKey,
      p_operator_key: operatorKey,
      p_effective_role: effectiveRole,
      p_scopes: scopes,
      p_expected_version: expectedVersion,
      p_operation_id: operationId,
    });
    if (result.error) {
      logFailure("Managed operator assignment", result.error);
      return { message: safeFailure(result.error) };
    }
  } catch (error) {
    logFailure("Managed operator assignment", error);
    return { message: safeFailure(error) };
  }
  revalidatePath("/managed-clients");
  return { success: true, message: "Operator access was assigned." };
}

export async function revokeManagedServiceOperator(
  operationId: string,
  assignmentKey: string,
  expectedVersion: number,
  _: ActionState,
  _formData: FormData,
): Promise<ActionState> {
  void _;
  void _formData;
  if (!isCanonicalUuid(operationId)
    || operationId !== operationId.toLowerCase()
    || !MANAGED_KEY.test(assignmentKey)
    || !Number.isSafeInteger(expectedVersion)
    || expectedVersion < 1) {
    return { message: "The operator assignment could not be verified." };
  }
  try {
    const result = await rpc("revoke_managed_service_operator", {
      p_assignment_key: assignmentKey,
      p_expected_version: expectedVersion,
      p_operation_id: operationId,
    });
    if (result.error) {
      logFailure("Managed operator revocation", result.error);
      return { message: safeFailure(result.error) };
    }
  } catch (error) {
    logFailure("Managed operator revocation", error);
    return { message: safeFailure(error) };
  }
  revalidatePath("/managed-clients");
  return { success: true, message: "Operator access was revoked." };
}

export async function revokeManagedServiceRelationship(
  operationId: string,
  relationshipKey: string,
  expectedVersion: number,
  _: ActionState,
  _formData: FormData,
): Promise<ActionState> {
  void _;
  void _formData;
  if (!isCanonicalUuid(operationId)
    || operationId !== operationId.toLowerCase()
    || !MANAGED_KEY.test(relationshipKey)
    || !Number.isSafeInteger(expectedVersion)
    || expectedVersion < 1) {
    return { message: "The managed-service relationship could not be verified." };
  }
  try {
    const result = await rpc("revoke_managed_service_relationship", {
      p_relationship_key: relationshipKey,
      p_expected_version: expectedVersion,
      p_operation_id: operationId,
    });
    if (result.error) {
      logFailure("Managed relationship revocation", result.error);
      return { message: safeFailure(result.error) };
    }
  } catch (error) {
    logFailure("Managed relationship revocation", error);
    return { message: safeFailure(error) };
  }
  revalidatePath("/managed-clients");
  return { success: true, message: "Managed-service access was revoked." };
}

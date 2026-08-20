"use server";

import { z } from "zod";

import {
  clientServiceCommandFailure,
  executeCatalogClientServiceAssignment,
  executeClientServiceCommand,
  type ClientServiceCommandFailure,
  type ClientServiceCommandName,
  type ClientServiceCommandResult,
  type CatalogClientServiceAssignmentResult,
} from "@/lib/client-services";
import { hasExactOwnDataKeys, isCanonicalUuid } from "@/lib/validation";

export type ClientServiceActionResult =
  | { ok: true; clientService: ClientServiceCommandResult }
  | { ok: false; code: ClientServiceCommandFailure };
export type CatalogClientServiceAssignmentActionResult =
  | { ok: true; clientService: CatalogClientServiceAssignmentResult }
  | { ok: false; code: ClientServiceCommandFailure };

const uuid = z.string().refine(isCanonicalUuid);
const createInput = z.object({
  operationId: uuid,
  clientId: uuid,
  serviceDefinitionId: uuid,
}).strict();
const catalogCreateInput = z.object({
  operationId: uuid,
  clientId: uuid,
  serviceCode: z.string().regex(/^[a-z][a-z0-9_]{0,63}$/),
}).strict();
const ownerInput = z.object({
  operationId: uuid,
  clientServiceId: uuid,
  primaryOwnerMembershipId: uuid.nullable(),
}).strict();
const lifecycleInput = z.object({
  operationId: uuid,
  clientServiceId: uuid,
}).strict();

function safeInput<T extends z.ZodType>(
  schema: T,
  value: unknown,
  keys: readonly string[],
): z.output<T> | null {
  if (!hasExactOwnDataKeys(value, keys)) return null;
  const descriptors = Object.getOwnPropertyDescriptors(value);
  if (keys.some((key) => descriptors[key]?.enumerable !== true)) return null;
  const parsed = schema.safeParse(value);
  return parsed.success ? parsed.data : null;
}

async function run(
  rpcName: ClientServiceCommandName,
  args: Record<string, unknown>,
): Promise<ClientServiceActionResult> {
  try {
    const clientService = await executeClientServiceCommand(rpcName, args);
    return { ok: true, clientService };
  } catch (error) {
    return { ok: false, code: clientServiceCommandFailure(error) };
  }
}

export async function createClientServiceAction(
  input: unknown,
): Promise<ClientServiceActionResult> {
  const parsed = safeInput(createInput, input, [
    "operationId", "clientId", "serviceDefinitionId",
  ]);
  if (!parsed) return { ok: false, code: "CLIENT_SERVICE_INVALID_INPUT" };
  return run("create_client_service", {
    p_operation_id: parsed.operationId,
    p_client_id: parsed.clientId,
    p_service_definition_id: parsed.serviceDefinitionId,
  });
}

export async function createClientServiceFromCatalogAction(
  input: unknown,
): Promise<CatalogClientServiceAssignmentActionResult> {
  const parsed = safeInput(catalogCreateInput, input, [
    "operationId", "clientId", "serviceCode",
  ]);
  if (!parsed) return { ok: false, code: "CLIENT_SERVICE_INVALID_INPUT" };
  try {
    const clientService = await executeCatalogClientServiceAssignment({
      p_operation_id: parsed.operationId,
      p_client_id: parsed.clientId,
      p_service_code: parsed.serviceCode,
    });
    return { ok: true, clientService };
  } catch (error) {
    return { ok: false, code: clientServiceCommandFailure(error) };
  }
}

export async function setClientServiceOwnerAction(
  input: unknown,
): Promise<ClientServiceActionResult> {
  const parsed = safeInput(ownerInput, input, [
    "operationId", "clientServiceId", "primaryOwnerMembershipId",
  ]);
  if (!parsed) return { ok: false, code: "CLIENT_SERVICE_INVALID_INPUT" };
  return run("set_client_service_owner", {
    p_client_service_id: parsed.clientServiceId,
    p_operation_id: parsed.operationId,
    p_primary_owner_membership_id: parsed.primaryOwnerMembershipId,
  });
}

async function lifecycleAction(
  rpcName: "activate_client_service" | "pause_client_service"
    | "resume_client_service" | "end_client_service",
  input: unknown,
): Promise<ClientServiceActionResult> {
  const parsed = safeInput(lifecycleInput, input, [
    "operationId", "clientServiceId",
  ]);
  if (!parsed) return { ok: false, code: "CLIENT_SERVICE_INVALID_INPUT" };
  return run(rpcName, {
    p_client_service_id: parsed.clientServiceId,
    p_operation_id: parsed.operationId,
  });
}

export async function activateClientServiceAction(
  input: unknown,
): Promise<ClientServiceActionResult> {
  return lifecycleAction("activate_client_service", input);
}

export async function pauseClientServiceAction(
  input: unknown,
): Promise<ClientServiceActionResult> {
  return lifecycleAction("pause_client_service", input);
}

export async function resumeClientServiceAction(
  input: unknown,
): Promise<ClientServiceActionResult> {
  return lifecycleAction("resume_client_service", input);
}

export async function endClientServiceAction(
  input: unknown,
): Promise<ClientServiceActionResult> {
  return lifecycleAction("end_client_service", input);
}

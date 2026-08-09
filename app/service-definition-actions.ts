"use server";

import { z } from "zod";

import {
  executeServiceDefinitionCommand,
  serviceDefinitionCommandFailure,
  type ServiceDefinitionCommandFailure,
  type ServiceDefinitionCommandName,
  type ServiceDefinitionCommandResult,
} from "@/lib/service-definitions";
import { hasExactOwnDataKeys, isCanonicalUuid } from "@/lib/validation";

export type ServiceDefinitionActionResult =
  | { ok: true; serviceDefinition: ServiceDefinitionCommandResult }
  | { ok: false; code: ServiceDefinitionCommandFailure };

const uuid = z.string().refine(isCanonicalUuid);
const serviceCode = z.string().regex(/^[a-z][a-z0-9_]{0,63}$/);
const unsafeText = /[<>\u0000-\u001f\u007f-\u009f]/u;
const canonicalText = (maximum: number) => z.string()
  .transform((value) => value.normalize("NFKC").trim())
  .pipe(z.string().refine(
    (value) => [...value].length >= 1
      && [...value].length <= maximum
      && !unsafeText.test(value),
  ));
const description = canonicalText(1000).nullable();

const createInput = z.object({
  operationId: uuid,
  code: serviceCode,
  name: canonicalText(120),
  description,
}).strict();
const updateInput = z.object({
  operationId: uuid,
  serviceDefinitionId: uuid,
  name: canonicalText(120),
  description,
}).strict();
const lifecycleInput = z.object({
  operationId: uuid,
  serviceDefinitionId: uuid,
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
  rpcName: ServiceDefinitionCommandName,
  args: Record<string, unknown>,
): Promise<ServiceDefinitionActionResult> {
  try {
    const serviceDefinition = await executeServiceDefinitionCommand(
      rpcName,
      args,
    );
    return { ok: true, serviceDefinition };
  } catch (error) {
    return { ok: false, code: serviceDefinitionCommandFailure(error) };
  }
}

export async function createServiceDefinitionAction(
  input: unknown,
): Promise<ServiceDefinitionActionResult> {
  const parsed = safeInput(createInput, input, [
    "operationId", "code", "name", "description",
  ]);
  if (!parsed) return { ok: false, code: "SERVICE_DEFINITION_INVALID_INPUT" };
  return run("create_service_definition", {
    p_operation_id: parsed.operationId,
    p_code: parsed.code,
    p_name: parsed.name,
    p_description: parsed.description,
  });
}

export async function updateServiceDefinitionAction(
  input: unknown,
): Promise<ServiceDefinitionActionResult> {
  const parsed = safeInput(updateInput, input, [
    "operationId", "serviceDefinitionId", "name", "description",
  ]);
  if (!parsed) return { ok: false, code: "SERVICE_DEFINITION_INVALID_INPUT" };
  return run("update_service_definition", {
    p_service_definition_id: parsed.serviceDefinitionId,
    p_operation_id: parsed.operationId,
    p_name: parsed.name,
    p_description: parsed.description,
  });
}

async function lifecycleAction(
  rpcName: "activate_service_definition" | "retire_service_definition",
  input: unknown,
): Promise<ServiceDefinitionActionResult> {
  const parsed = safeInput(lifecycleInput, input, [
    "operationId", "serviceDefinitionId",
  ]);
  if (!parsed) return { ok: false, code: "SERVICE_DEFINITION_INVALID_INPUT" };
  return run(rpcName, {
    p_service_definition_id: parsed.serviceDefinitionId,
    p_operation_id: parsed.operationId,
  });
}

export async function activateServiceDefinitionAction(
  input: unknown,
): Promise<ServiceDefinitionActionResult> {
  return lifecycleAction("activate_service_definition", input);
}

export async function retireServiceDefinitionAction(
  input: unknown,
): Promise<ServiceDefinitionActionResult> {
  return lifecycleAction("retire_service_definition", input);
}

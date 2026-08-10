"use server";

import { z } from "zod";

import {
  executeServiceObligationCommand,
  serviceObligationCommandFailure,
  type ServiceObligationCommandFailure,
  type ServiceObligationCommandName,
  type ServiceObligationCommandResult,
} from "@/lib/service-obligations";
import { hasExactOwnDataKeys, isCanonicalUuid } from "@/lib/validation";

export type ServiceObligationActionResult =
  | { ok: true; serviceObligation: ServiceObligationCommandResult }
  | { ok: false; code: ServiceObligationCommandFailure };

const uuid = z.string().refine(isCanonicalUuid);
const code = z.string().regex(/^[a-z][a-z0-9_]{0,63}$/);
const unsafeText = /[<>\u0000-\u001f\u007f-\u009f]/u;
const canonicalText = (maximum: number) => z.string()
  .transform((value) => value.normalize("NFKC").trim())
  .pipe(z.string().refine(
    (value) => [...value].length >= 1
      && [...value].length <= maximum
      && !unsafeText.test(value),
  ));
const description = canonicalText(1000).nullable();
const scheduleType = z.enum(["one_time", "weekly", "monthly"]);
const businessDate = z.iso.date();

const createInput = z.object({
  operationId: uuid,
  clientServiceId: uuid,
  code,
  title: canonicalText(160),
  description,
  scheduleType,
  anchorOn: businessDate,
}).strict();
const updateInput = z.object({
  operationId: uuid,
  serviceObligationId: uuid,
  title: canonicalText(160),
  description,
  scheduleType,
  anchorOn: businessDate,
}).strict();
const lifecycleInput = z.object({
  operationId: uuid,
  serviceObligationId: uuid,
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
  rpcName: ServiceObligationCommandName,
  args: Record<string, unknown>,
): Promise<ServiceObligationActionResult> {
  try {
    const serviceObligation = await executeServiceObligationCommand(
      rpcName,
      args,
    );
    return { ok: true, serviceObligation };
  } catch (error) {
    return { ok: false, code: serviceObligationCommandFailure(error) };
  }
}

export async function createServiceObligationAction(
  input: unknown,
): Promise<ServiceObligationActionResult> {
  const parsed = safeInput(createInput, input, [
    "operationId", "clientServiceId", "code", "title", "description",
    "scheduleType", "anchorOn",
  ]);
  if (!parsed) return { ok: false, code: "SERVICE_OBLIGATION_INVALID_INPUT" };
  return run("create_service_obligation", {
    p_operation_id: parsed.operationId,
    p_client_service_id: parsed.clientServiceId,
    p_code: parsed.code,
    p_title: parsed.title,
    p_description: parsed.description,
    p_schedule_type: parsed.scheduleType,
    p_anchor_on: parsed.anchorOn,
  });
}

export async function updateServiceObligationAction(
  input: unknown,
): Promise<ServiceObligationActionResult> {
  const parsed = safeInput(updateInput, input, [
    "operationId", "serviceObligationId", "title", "description",
    "scheduleType", "anchorOn",
  ]);
  if (!parsed) return { ok: false, code: "SERVICE_OBLIGATION_INVALID_INPUT" };
  return run("update_service_obligation", {
    p_service_obligation_id: parsed.serviceObligationId,
    p_operation_id: parsed.operationId,
    p_title: parsed.title,
    p_description: parsed.description,
    p_schedule_type: parsed.scheduleType,
    p_anchor_on: parsed.anchorOn,
  });
}

async function lifecycleAction(
  rpcName: "activate_service_obligation" | "retire_service_obligation",
  input: unknown,
): Promise<ServiceObligationActionResult> {
  const parsed = safeInput(lifecycleInput, input, [
    "operationId", "serviceObligationId",
  ]);
  if (!parsed) return { ok: false, code: "SERVICE_OBLIGATION_INVALID_INPUT" };
  return run(rpcName, {
    p_service_obligation_id: parsed.serviceObligationId,
    p_operation_id: parsed.operationId,
  });
}

export async function activateServiceObligationAction(
  input: unknown,
): Promise<ServiceObligationActionResult> {
  return lifecycleAction("activate_service_obligation", input);
}

export async function retireServiceObligationAction(
  input: unknown,
): Promise<ServiceObligationActionResult> {
  return lifecycleAction("retire_service_obligation", input);
}
